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

package apps::thales::safecore::ems::mode::passwordexpiration;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded change_seconds/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);
use DateTime;
use DateTime::Locale;
use POSIX;

my $unitdiv = { s => 1, w => 604800, d => 86400, h => 3600, m => 60 };
my $unitdiv_long = { s => 'seconds', w => 'weeks', d => 'days', h => 'hours', m => 'minutes' };

sub custom_expires_perfdata {
    my ($self, %options) = @_;

    $self->{output}->perfdata_add(
        nlabel => $self->{nlabel} . '.' . $unitdiv_long->{ $self->{instance_mode}->{option_results}->{unit} },
        unit => $self->{instance_mode}->{option_results}->{unit},
        instances => [$self->{result_values}->{role}],
        value => floor($self->{result_values}->{expires_seconds} / $unitdiv->{ $self->{instance_mode}->{option_results}->{unit} }),
        warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning-' . $self->{thlabel}),
        critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical-' . $self->{thlabel}),
        min => 0
    );
}

sub custom_expires_threshold {
    my ($self, %options) = @_;

    return $self->{perfdata}->threshold_check(
        value => floor($self->{result_values}->{expires_seconds} / $unitdiv->{ $self->{instance_mode}->{option_results}->{unit} }),
        threshold => [
            { label => 'critical-' . $self->{thlabel}, exit_litteral => 'critical' },
            { label => 'warning-'. $self->{thlabel}, exit_litteral => 'warning' },
            { label => 'unknown-'. $self->{thlabel}, exit_litteral => 'unknown' }
        ]
    );
}

sub prefix_role_output {
    my ($self, %options) = @_;

    return sprintf(
        "role '%s' ",
        $options{instance_value}->{role}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'roles', type => COUNTER_TYPE_INSTANCE, cb_prefix_output => 'prefix_role_output', message_multiple => 'All password expiration roles are ok', skipped_code => { NO_VALUE() => 1 } }
    ];

    $self->{maps_counters}->{roles} = [
        {
            label => 'status',
            type => COUNTER_KIND_TEXT,
            critical_default => '%{state} =~ /expired/i',
            set => {
                key_values => [ { name => 'state' }, { name => 'role' } ],
                output_template => 'state: %{state}',
                closure_custom_perfdata => sub { return 0; },
                closure_custom_threshold_check => \&catalog_status_threshold_ng
            }
        },
        { label => 'password-expires', nlabel => 'role.password.expires', set => {
                key_values      => [ { name => 'expires_seconds' }, { name => 'expires_human' }, { name => 'role' } ],
                output_template => 'expires in %s',
                output_use => 'expires_human',
                closure_custom_perfdata => $self->can('custom_expires_perfdata'),
                closure_custom_threshold_check => $self->can('custom_expires_threshold')
            }
        }
    ];
}

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options, force_new_perfdata => 1);
    bless $self, $class;

    $options{options}->add_options(arguments => {
        'include-role:s' => { name => 'include_role',  default => '' },
        'exclude-role:s' => { name => 'exclude_role',  default => '' },
        'unit:s'         => { name => 'unit',          default => 'd' }
    });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::check_options(%options);

    if ($self->{option_results}->{unit} eq '' || !defined($unitdiv->{$self->{option_results}->{unit}})) {
        $self->{option_results}->{unit} = 'd';
    }
}

sub manage_selection {
    my ($self, %options) = @_;

    my $abbrs = DateTime::Locale->load('en-US')->month_format_abbreviated;
    my %months = ();
    for (my $i = 1; $i <= scalar(@$abbrs); $i++) {
        $months{ $abbrs->[$i - 1] } = $i;
    }

    my $ctime = time();
    my $data = $options{custom}->get_user_password_validity();

    $self->{roles} = {};
    foreach my $entry (@$data) {
        next if is_excluded($entry->{role}, $self->{option_results}->{include_role}, $self->{option_results}->{exclude_role});

        my ($state, $expires_seconds, $expires_human) = ('ok');
        if (!defined($entry->{expiration_date})) {
            $state = 'never';
        } elsif ($entry->{expiration_date} =~ /^\S+\s+(\S+)\s+(\S+)\s+(\S+):(\S+):(\S+)\s+(\S+)\s+(\S+)/) { # Mon Sep 5 00:00:00 UTC 2022
            my ($month, $day, $hour, $min, $sec, $tz, $year) = ($1, $2, $3, $4, $5, $6, $7);
            my $dt = DateTime->new(year => $year, month => $months{$month}, day => $day, hour => $hour, minute => $min, second => $sec, time_zone => $tz);
            $expires_seconds = $dt->epoch() - $ctime;
            if ($expires_seconds < 0) {
                $expires_seconds = 0;
                $state = 'expired';
            }
            $expires_human = change_seconds(value => $expires_seconds);
        }

        $self->{roles}->{ $entry->{role} } = {
            role            => $entry->{role},
            state           => $state,
            expires_seconds => $expires_seconds,
            expires_human   => $expires_human
        };
    }
}

1;

__END__

=head1 MODE

Check EMS password expiration.

=over 8

=item B<--include-role>

Include password roles (regexp).

=item B<--exclude-role>

Exclude password roles (regexp).

=item B<--unknown-status>

Define the conditions to match for the status to be UNKNOWN.
You can use the following variables: C<%{role}>, C<%{state}>

=item B<--warning-status>

Define the conditions to match for the status to be WARNING.
You can use the following variables: C<%{role}>, C<%{state}>

=item B<--critical-status>

Define the conditions to match for the status to be CRITICAL (default: C<%{state} =~ /expired/i>).
You can use the following variables: C<%{role}>, C<%{state}>

=item B<--unit>

Select the time unit for the expiration threshold. May be 's' for seconds, 'm' for minutes, 'h' for hours, 'd' for days, 'w' for weeks. Default is days.

=item B<--warning-password-expires>

Threshold.

=item B<--critical-password-expires>

Threshold.

=back

=cut
