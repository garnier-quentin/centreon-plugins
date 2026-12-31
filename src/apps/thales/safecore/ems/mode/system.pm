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

package apps::thales::safecore::ems::mode::system;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::misc qw/change_seconds/;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);
use DateTime;
use POSIX;

my $unitdiv = { s => 1, w => 604800, d => 86400, h => 3600, m => 60 };
my $unitdiv_long = { s => 'seconds', w => 'weeks', d => 'days', h => 'hours', m => 'minutes' };

sub custom_uptime_output {
    my ($self, %options) = @_;

    return sprintf(
        'system uptime is %s',
        change_seconds(value => $self->{result_values}->{uptime}, start => 'd')
    );
}

sub custom_uptime_perfdata {
    my ($self, %options) = @_;

    $self->{output}->perfdata_add(
        nlabel => 'system.uptime.' . $unitdiv_long->{ $self->{instance_mode}->{option_results}->{unit} },
        value => floor($self->{result_values}->{uptime} / $unitdiv->{ $self->{instance_mode}->{option_results}->{unit} }),
        warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning-' . $self->{thlabel}),
        critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical-' . $self->{thlabel}),
        min => 0
    );
}

sub custom_uptime_threshold {
    my ($self, %options) = @_;

    return $self->{perfdata}->threshold_check(
        value => floor($self->{result_values}->{uptime} / $unitdiv->{ $self->{instance_mode}->{option_results}->{unit} }),
        threshold => [
            { label => 'critical-' . $self->{thlabel}, exit_litteral => 'critical' },
            { label => 'warning-'. $self->{thlabel}, exit_litteral => 'warning' },
            { label => 'unknown-'. $self->{thlabel}, exit_litteral => 'unknown' }
        ]
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL }
    ];

    $self->{maps_counters}->{global} = [
        {
            label => 'ems-information',
            type => COUNTER_KIND_TEXT,
            set => {
                key_values => [
                    { name => 'coreId' }, { name => 'buildDate' }, { name => 'safeCoreVersion' }
                ],
                output_template => 'EMS SafeCore %{safeCoreVersion} [Core ID: %{coreId}] [build date: %{buildDate}]',
                closure_custom_perfdata => sub { return 0; },
                closure_custom_threshold_check => \&catalog_status_threshold_ng
            }
        },
        { label => 'uptime', set => {
                key_values => [ { name => 'uptime' } ],
                closure_custom_output => $self->can('custom_uptime_output'),
                closure_custom_perfdata => $self->can('custom_uptime_perfdata'),
                closure_custom_threshold_check => $self->can('custom_uptime_threshold')
            }
        }
    ];
}

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options, force_new_perfdata => 1);
    bless $self, $class;

    $options{options}->add_options(arguments => {
        'unit:s' => { name => 'unit', default => 's' }
    });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::check_options(%options);

    if ($self->{option_results}->{unit} eq '' || !defined($unitdiv->{$self->{option_results}->{unit}})) {
        $self->{option_results}->{unit} = 's';
    }
}

sub manage_selection {
    my ($self, %options) = @_;

    my $info = $options{custom}->get_system_info();

    my $coreId = 'unknown';
    $coreId = $1 if ($info =~ /Core ID:\s+(\S+)/);

    my $buildDate = 'unknown';
    $buildDate = $1 if ($info =~ /Build date:\n(\S+)/ms);
    
    my $safeCoreVersion = 'unknown';
    $safeCoreVersion = $1 if ($info =~ /SafeCore\s+(\S+)/ms);

    $self->{global} = { coreId => $coreId, buildDate => $buildDate, safeCoreVersion => $safeCoreVersion };
    
    my $uptime = $options{custom}->get_system_uptime();
    # format: 2022-05-17 06:53:25
    if ($uptime =~ /^(\S+)-(\S+)-(\S+)\s+(\S+):(\S+):(\S+)/) {
        my ($year, $month, $day, $hour, $min, $sec) = ($1, $2, $3, $4, $5, $6);
        my $dt = DateTime->new(year => $year, month => $month, day => $day, hour => $hour, minute => $min, second => $sec, time_zone => 'UTC');
        $self->{global}->{uptime} = time() - $dt->epoch();
    }
}

1;

__END__

=head1 MODE

Check EMS system informations.

=over 8

=item B<--unit>

Select the time unit for the performance data and thresholds. May be 's' for seconds, 'm' for minutes, 'h' for hours, 'd' for days, 'w' for weeks. Default is seconds.

=item B<--unknown-ems-information>

Define the conditions to match for the status to be UNKNOWN.
You can use the following variables: C<%{coreId}>, C<%{buildDate}>, C<%{safeCoreVersion}>

=item B<--warning-ems-information>

Define the conditions to match for the status to be WARNING.
You can use the following variables: C<%{coreId}>, C<%{buildDate}>, C<%{safeCoreVersion}>

=item B<--critical-ems-information>

Define the conditions to match for the status to be CRITICAL.
You can use the following variables: C<%{coreId}>, C<%{buildDate}>, C<%{safeCoreVersion}>

=back

=cut
