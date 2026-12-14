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

package apps::maxscale::api::custom::api;

use strict;
use warnings;
use centreon::plugins::http;
use centreon::plugins::misc qw/json_decode is_empty/;
use centreon::plugins::constants qw(:messages);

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
            'username:s'             => { name => 'username',       default => '', not_empty => 1 },
            'password:s'             => { name => 'password',       default => '', not_empty => 1 },
            'port:s'                 => { name => 'port',           default => 8989 },
            'proto:s'                => { name => 'proto',          default => 'http' },
            'timeout:s'              => { name => 'timeout',        default => 50 },
            'api-path:s'             => { name => 'api_path',       default => '/v1' },
            'unknown-http-status:s'  => { name => 'unknown_http_status', default => '%{http_code} < 200 or %{http_code} >= 300' },
            'warning-http-status:s'  => { name => 'warning_http_status' },
            'critical-http-status:s' => { name => 'critical_http_status' }
        });
    }
    $options{options}->add_help(package => __PACKAGE__, sections => 'REST API OPTIONS', once => 1);

    $self->{output} = $options{output};
    $self->{http} = centreon::plugins::http->new(%options, default_backend => 'curl');
    
    return $self;
}

sub set_options {
    my ($self, %options) = @_;

    $self->{option_results} = $options{option_results};
}

sub set_defaults {}

sub check_options {
    my ($self, %options) = @_;

    $self->{$_} = $self->{option_results}->{$_} foreach qw/hostname api_path username password unknown_http_status warning_http_status critical_http_status/;

    return 0;
}

sub get_connection_info {
    my ($self, %options) = @_;

    return $self->{hostname} . $self->{option_results}->{port};
}

sub settings {
    my ($self, %options) = @_;

    return if $self->{settings_done};
    $self->{option_results}->{credentials} = 1;
    $self->{option_results}->{basic} = 1;
    $self->{http}->set_options(%{$self->{option_results}});
    $self->{settings_done} = 1;
}

sub request_api {
    my ($self, %options) = @_;

    $self->settings();
    my ($content) = $self->{http}->request(
        hostname => $self->{api_domain},
        url_path => $self->{api_path} . $options{endpoint},
        get_param => $options{get_param},
        header => [
            'Accept: application/json'
        ],
        unknown_status => $self->{unknown_http_status},
        warning_status => $self->{warning_http_status},
        critical_status => $self->{critical_http_status}
    );

    $self->{output}->option_exit(short_msg => "API returns empty content [code: '" . $self->{http}->get_code() . "'] [message: '" . $self->{http}->get_message() . "']")
        if is_empty($content);

    my $decoded = json_decode($content, output => $self->{output}, no_exit => 1);
    $self->{output}->option_exit(short_msg => MSG_JSON_DECODE_ERROR)
        unless $decoded;

    return $decoded;
}

sub get_servers {
    my ($self, %options) = @_;

    my $data = $self->request_api(endpoint => '/servers');
    
    return $data->{data};
}

sub get_listeners {
    my ($self, %options) = @_;

    my $data = $self->request_api(endpoint => '/listeners');
    
    return $data->{data};
}

sub get_services {
    my ($self, %options) = @_;

    my $data = $self->request_api(endpoint => '/services');
    
    return $data->{data};
}

sub get_threads {
    my ($self, %options) = @_;

    my $data = $self->request_api(endpoint => '/maxscale/threads');
    
    return $data->{data};
}

1;

__END__

=head1 NAME

MariaDB MaxScale Rest API

=head1 REST API OPTIONS

MariaDB MaxScale Rest API

=over 8

=item B<--hostname>

Define the hostname for MaxScale API

=item B<--username>

Define HTTP basic username.

=item B<--password>

Define HTTP basic password.

=item B<--port>

Port used (default: C<8989>)

=item B<--proto>

Define C<https> if needed (default: C<http>)

=item B<--timeout>

Set timeout in seconds (default: C<50>).

=item B<--api-path>

Define the base path of the API endpoints (default: C</v1>).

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

=back

=head1 DESCRIPTION

B<custom>.

=cut
