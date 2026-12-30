#
# Copyright 2026-Present Centreon (http://www.centreon.com/)
#
# Centreon is a full-fledged industry-strength solution that meets
# the needs in IT infrastructure and application monitoring for
# service performance.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

package apps::thales::safecore::custom::api;

use strict;
use warnings;
use centreon::plugins::http;
use centreon::plugins::statefile;
use centreon::plugins::misc qw/json_decode is_empty/;
use centreon::plugins::constants qw(:messages);
use Digest::SHA qw(sha256_hex);
use JSON::XS;

sub new {
    my ($class, %options) = @_;
    my $self  = {};
    bless $self, $class;

    if (!defined($options{output})) {
        print "Class Custom: Need to specify 'output' argument.\n";
        exit 3;
    }
    $options{output}->option_exit(short_msg => "Class Custom: Need to specify 'options' argument.")
        unless $options{options};
    
    if (!defined($options{noptions})) {
        $options{options}->add_options(arguments => {
            'hostname:s'             => { name => 'hostname',       default => '', not_empty => 1 },
            'api-username:s'         => { name => 'api_username',   default => '', not_empty => 1 },
            'api-password:s'         => { name => 'api_password',   default => '', not_empty => 1 },
            'port:s'                 => { name => 'port',           default => 80 },
            'proto:s'                => { name => 'proto',          default => 'http' },
            'timeout:s'              => { name => 'timeout',        default => 50 },
            'unknown-http-status:s'  => { name => 'unknown_http_status', default => '%{http_code} < 200 or %{http_code} >= 300' },
            'warning-http-status:s'  => { name => 'warning_http_status' },
            'critical-http-status:s' => { name => 'critical_http_status' },
            'cert-file:s'            => { name => 'cert_file' },
            'key-file:s'             => { name => 'key_file' },
            'cacert-file:s'          => { name => 'cacert_file' },
            'cert-pwd:s'             => { name => 'cert_pwd' }
        });
    }
    $options{options}->add_help(package => __PACKAGE__, sections => 'REST API OPTIONS', once => 1);

    $self->{output} = $options{output};
    $self->{http} = centreon::plugins::http->new(%options, default_backend => 'curl');
    $self->{cache_connect} = centreon::plugins::statefile->new(%options);
    
    return $self;
}

sub set_options {
    my ($self, %options) = @_;

    $self->{option_results} = $options{option_results};
}

sub set_defaults {}

sub check_options {
    my ($self, %options) = @_;

    $self->{$_} = $self->{option_results}->{$_} foreach qw/hostname api_username api_password unknown_http_status warning_http_status critical_http_status/;

    $self->{cache_connect}->check_options(option_results => $self->{option_results});

    return 0;
}

sub get_connection_info {
    my ($self, %options) = @_;

    return $self->{hostname} . $self->{option_results}->{port};
}

sub settings {
    my ($self, %options) = @_;

    return if $self->{settings_done};
    $self->{http}->set_options(%{$self->{option_results}});
    $self->{settings_done} = 1;
}

sub clean_login_secid {
    my ($self, %options) = @_;

    my $datas = { updated => time() };
    $self->{cache_connect}->write(data => $datas);
}

sub get_login_secid {
    my ($self, %options) = @_;

    my $has_cache_file = $self->{cache_connect}->read(statefile => 'safecore_api_' . sha256_hex($self->get_connection_info()));
    my $secid = $self->{cache_connect}->get(name => 'secid');
    my $sha_secret_cache = $self->{cache_connect}->get(name => 'sha_secret');
    my $sha_secret = sha256_hex($self->{api_username} . $self->{api_password});

    if ($has_cache_file == 0
        || !defined($secid)
        || (defined($sha_secret_cache) && $sha_secret_cache ne $sha_secret)
        ) {
        my $json_request = {
            username => $self->{api_username},
            password => $self->{api_password}
        };
        my $encoded;
        eval {
            $encoded = encode_json($json_request);
        };
        if ($@) {
            $self->{output}->option_exit(short_msg =>
                'An error occurred while encoding login string.');
        }

        my $content = $self->{http}->request(
            method          => 'POST',
            url_path        => '/ws/_login',
            query_form_post => $encoded,
            header          => [ 'Content-Type: application/json' ],
            unknown_status  => $self->{unknown_http_status},
            warning_status  => $self->{warning_http_status},
            critical_status => $self->{critical_http_status}
        );

        my (@cookies) = $self->{http}->get_header(name => 'Set-Cookie');
        foreach my $cookie (@cookies) {
            $secid = $1 if ($cookie =~ /SECID=(.+?);/);
        }

        if (is_empty($secid)) {
            $self->{output}->option_exit(short_msg => "Cannot get login SECID");
        }

        my $datas = {
            updated => time(),
            secid => $secid,
            sha_secret => $sha_secret
        };

        $self->{cache_connect}->write(data => $datas);
    }

    return $secid;
}

sub request_api {
    my ($self, %options) = @_;

    my %params = ();
    if (defined($options{eqctl_api_command})) {
        $params{url_path} = $options{eqctl_api_command};
        $params{method} = 'GET';
    } elsif (defined($options{eqctl_role})) {
        $params{url_path} = '/safecore/expert/' . $options{eqctl_role};
        $params{post_params} = {
            'command' => $options{eqctl_command}
        };
        $params{method} = 'POST';
    }

    $self->settings();
    my $secid = $self->get_login_secid();
    my ($content) = $self->{http}->request(
        header => [
            'Accept: application/json',
            'Cookie: SECID=' . $secid
        ],
        unknown_status => '',
        warning_status => '',
        critical_status => '',
        %params
    );

    # Maybe token is invalid. so we retry
    if ($self->{http}->get_code() < 200 || $self->{http}->get_code() >= 300) {
        $self->clean_login_secid();
        $secid = $self->get_login_secid();
        ($content) = $self->{http}->request(
            header => [
                'Accept: application/json',
                'Cookie: SECID=' . $secid
            ],
            unknown_status => $self->{unknown_http_status},
            warning_status => $self->{warning_http_status},
            critical_status => $self->{critical_http_status},
            %params
        );
    }

    $self->{output}->option_exit(short_msg => "API returns empty content [code: '" . $self->{http}->get_code() . "'] [message: '" . $self->{http}->get_message() . "']")
        if is_empty($content);

    if (!is_empty($options{is_json})) {
        my $decoded = json_decode($content, output => $self->{output}, no_exit => 1);
        $self->{output}->option_exit(short_msg => MSG_JSON_DECODE_ERROR)
            unless $decoded;
        return $decoded;
    }

    return $content;
}

sub get_diagnostic_status {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_api_command => '/diagnostic/status',
        is_json => 1
    );

    return $data;
}

sub get_diagnostic_health {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_api_command => '/diagnostic/health',
        is_json => 1
    );

    return $data;
}

sub get_user_password_validity {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'opersec',
        eqctl_command => 'user-password-validity-list-json',
        is_json       => 1
    );

    return $data;
}

sub get_ems_ntp_servers_status {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'opernet',
        eqctl_command => 'ems-ntp-server-status'
    );

    return $data;
}

sub get_system_uptime {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'operloc',
        eqctl_command => 'system-uptime'
    );

    return $data;
}

sub get_system_info {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'operloc',
        eqctl_command => 'system-info'
    );

    return $data;
}

sub list_vm {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_api_command => '/safecore/vm/list',
        is_json           => 1
    );

    return $data;
}

sub get_vm_stats {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'opernet',
        eqctl_command => 'vm-guest-stats ' . $options{vm_name}
    );

    return $data;
}

sub get_host_conf_net {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'opernet',
        eqctl_command => 'conf-net-show-json',
        is_json       => 1
    );

    return $data;
}

sub get_host_load {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'opernet',
        eqctl_command => 'system-load-json',
        is_json       => 1
    );

    return $data;
}

sub get_vm_disk_size {
    my ($self, %options) = @_;

    my $size = $self->request_api(
        eqctl_role    => 'opernet',
        eqctl_command => 'vm-disk-size'
    );

    my $available = $self->request_api(
        eqctl_api_command => '/safecore/vm/availableSpace',
    );

    return ($size, $available);
}

sub list_storage_adapter {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'operloc',
        eqctl_command => 'storage-adapter-list'
    );

    return $data;
}

sub get_storage_virtual_drive_status {
    my ($self, %options) = @_;

    my $data = $self->request_api(
        eqctl_role    => 'operloc',
        eqctl_command => 'storage-virtual-drive-status-json ' . $options{storage_adapter_index},
        is_json       => 1
    );

    return $data;
}

1;

__END__

=head1 NAME

SafeCore EMS Rest API

=head1 REST API OPTIONS

SafeCore EMS Rest API

=over 8

=item B<--hostname>

Define the hostname for EMS API

=item B<--api-username>

Define API username.

=item B<--api-password>

Define API password.

=item B<--port>

Port used (default: C<80>)

=item B<--proto>

Define C<https> if needed (default: C<http>)

=item B<--timeout>

Set timeout in seconds (default: C<50>).

=item B<--unknown-http-status>

Define the conditions to match on the HTTP status for the returned status to be UNKNOWN
(default: C<< %{http_code} < 200 or %{http_code} >= 300 >>).
You can use the following variables: C<%{http_code}>

=item B<--warning-http-status>

Define the conditions to match on the HTTP status for the returned status to be WARNING.
You can use the following variables: C<%{http_code}>

=item B<--critical-http-status>

Define the conditions to match on the HTTP status for the returned status to be CRITICAL.
You can use the following variables: C<%{http_code}>

=item B<--cert-file>

Define certificate to send to the web server

=item B<--key-file>

Define key to send to the web server

=item B<--cacert-file>

Define root certificate to send to the web server

=item B<--cert-pwd>

Define certificate's password

=back

=head1 DESCRIPTION

B<custom>.

=cut
