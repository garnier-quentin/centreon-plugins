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

package apps::thales::safecore::ems::mode::health;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);

sub prefix_service_output {
    my ($self, %options) = @_;

    return sprintf(
        "service '%s' ",
        $options{instance_value}->{name}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL, prefix_output => 'Number of services ' },
        { name => 'services', type => COUNTER_TYPE_INSTANCE, cb_prefix_output => 'prefix_service_output', message_multiple => 'All services are ok' }
    ];

    $self->{maps_counters}->{global} = [
        {   label => 'services-detected', display_ok => 0, nlabel => 'services.detected.count',
            unknown_default => '@0',
            set => {
                key_values => [ { name => 'detected' } ],
                output_template => 'detected: %s',
                perfdatas => [
                    { template => '%s', min => 0 }
                ]
            }
        }
    ];

    $self->{maps_counters}->{services} = [
        {
            label => 'service-status',
            type => COUNTER_KIND_TEXT,
            critical_default => '%{state} !~ /OK/i',
            set => {
                key_values => [
                    { name => 'state' }, { name => 'name' }
                ],
                output_template => 'state: %{state}',
                closure_custom_perfdata => sub { return 0; },
                closure_custom_threshold_check => \&catalog_status_threshold_ng
            }
        }
    ];
}


sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options, force_new_perfdata => 1);
    bless $self, $class;

    $options{options}->add_options(arguments => {
        'include-name:s' => { name => 'include_name',  default => '' },
        'exclude-name:s' => { name => 'exclude_name',  default => '' }
    });

    return $self;
}

sub manage_selection {
    my ($self, %options) = @_;

    my $diag = $options{custom}->get_diagnostic_health();

    $self->{global} = { detected => 0 };
    $self->{services} = {};
    foreach my $service (values %{$diag->{diagnostics}}) {
        next if is_excluded($service->{id}, $self->{option_results}->{include_name}, $self->{option_results}->{exclude_name});

        $self->{services}->{ $service->{id} } = {
            name  => $service->{id},
            state => $service->{state}
        };

        $self->{global}->{detected}++;
    }
}

sub disco_format {
    my ($self, %options) = @_;

    $self->{output}->add_disco_format(elements => ['name', 'state']);
}

sub disco_show {
    my ($self, %options) = @_;

    $self->manage_selection(%options);
    foreach (values %{$self->{services}}) {
        $self->{output}->add_disco_entry(%$_);
    }
}

1;

__END__

=head1 MODE

Check EMS health services.

=over 8

=item B<--include-name>

Include service names (regexp).

=item B<--exclude-name>

Exclude service names (regexp).

=item B<--warning-services-detected>

Threshold.

=item B<--critical-services-detected>

Threshold.

=item B<--unknown-service-status>

Define the conditions to match for the status to be UNKNOWN.
You can use the following variables: C<%{name}>, C<%{state}>

=item B<--warning-service-status>

Define the conditions to match for the status to be WARNING.
You can use the following variables: C<%{name}>, C<%{state}>

=item B<--critical-service-status>

Define the conditions to match for the status to be CRITICAL (default: C<%{state} !~ /OK/i>).
You can use the following variables: C<%{name}>, C<%{state}>

=back

=cut
