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

package apps::maxscale::api::mode::services;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);
use Digest::SHA qw(sha256_hex);

sub service_long_output {
    my ($self, %options) = @_;

    return sprintf(
        "checking service '%s'",
        $options{instance_value}->{id}
    );
}

sub prefix_service_output {
    my ($self, %options) = @_;

    return sprintf(
        "service '%s' ",
        $options{instance_value}->{id}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL, prefix_output => 'Number of services ' },
        {
            name => 'services', type => COUNTER_TYPE_MULTIPLE, cb_prefix_output => 'prefix_service_output', cb_long_output => 'service_long_output', indent_long_output => '    ', message_multiple => 'All services are ok',
            group => [
                { name => 'status', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } },
                { name => 'router', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } },
                { name => 'stats', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } }
            ]
        }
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

    $self->{maps_counters}->{status} = [
        {
            label => 'service-status',
            type => COUNTER_KIND_TEXT,
            unknown_default  => '%{state} =~ /Unknown/i',
            warning_default  => '%{state} =~ /Stopped/i',
            critical_default => '%{state} =~ /Allocated|Failed/i',
            set => {
                key_values => [
                    { name => 'state' }, { name => 'id' }
                ],
                output_template => 'state: %{state}',
                closure_custom_perfdata => sub { return 0; },
                closure_custom_threshold_check => \&catalog_status_threshold_ng
            }
        }
    ];

    $self->{maps_counters}->{router} = [
        { label => 'service-router-queries', nlabel => 'service.router.queries.count', set => {
                key_values => [  { name => 'queries', diff => 1 }, { name => 'id' } ],
                output_template => 'router queries: %s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        }
    ];
 
    $self->{maps_counters}->{stats} = [
        { label => 'service-connections', nlabel => 'service.connections.count', set => {
                key_values => [  { name => 'connections' }, { name => 'id' } ],
                output_template => 'connections: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'service-total-connections', nlabel => 'service.connections.total.count', set => {
                key_values => [  { name => 'total_connections', diff => 1 }, { name => 'id' } ],
                output_template => 'total connections: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'service-active-operations', nlabel => 'service.operations.active.count', set => {
                key_values => [  { name => 'active_operations' }, { name => 'id' } ],
                output_template => 'active operations: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'service-failed-auths', nlabel => 'service.auths.failed.count', set => {
                key_values => [  { name => 'failed_auths', diff => 1 }, { name => 'id' } ],
                output_template => 'failed auths: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        }
    ];
}

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options, statefile => 1, force_new_perfdata => 1);
    bless $self, $class;

    $options{options}->add_options(arguments => {
        'include-id:s' => { name => 'include_id',  default => '' },
        'exclude-id:s' => { name => 'exclude_id',  default => '' }
    });

    return $self;
}

sub manage_selection {
    my ($self, %options) = @_;

    my $services = $options{custom}->get_services();

    $self->{global} = { detected => 0 };
    $self->{services} = {};
    foreach my $service (@$services) {
        next if is_excluded($service->{id}, $self->{option_results}->{include_id}, $self->{option_results}->{exclude_id});

        $self->{services}->{ $service->{id} } = {
            id => $service->{id},
            status => {
                id    => $service->{id},
                state => $service->{attributes}->{state}
            },
            router => {
                id      => $service->{id},
                queries => $service->{attributes}->{router_diagnostics}->{queries}
            },
            stats => {
                id                => $service->{id},
                failed_auths      => $service->{attributes}->{statistics}->{failed_auths},
                active_operations => $service->{attributes}->{statistics}->{active_operations},
                total_connections => $service->{attributes}->{statistics}->{total_connections},
                connections       => $service->{attributes}->{statistics}->{connections}
            }
        };

        $self->{global}->{detected}++;
    }

     $self->{cache_name} = 'maxscale_' . $self->{mode} . '_' . $options{custom}->get_connection_info() . '_' .
        sha256_hex(
            ($self->{option_results}->{filter_counters} // 'all') .
            ($self->{option_results}->{include_id}) .
            ($self->{option_results}->{exclude_id})
        );
}

sub disco_format {
    my ($self, %options) = @_;

    $self->{output}->add_disco_format(elements => ['id', 'state']);
}

sub disco_show {
    my ($self, %options) = @_;

    $self->manage_selection(%options);
    foreach (values %{$self->{services}}) {
        $self->{output}->add_disco_entry(%{$_->{status}});
    }
}

1;

__END__

=head1 MODE

Check services.

=over 8

=item B<--include-id>

Include service IDs (regexp).

=item B<--exclude-id>

Exclude service IDs (regexp).

=item B<--warning-services-detected>

Threshold.

=item B<--critical-services-detected>

Threshold.

=item B<--unknown-service-status>

Define the conditions to match for the status to be UNKNOWN (default: C<%{state} =~ /Unknown/i>).
You can use the following variables: C<%{id}>, C<%{state}>

=item B<--warning-service-status>

Define the conditions to match for the status to be WARNING (default: C<%{state} =~ /Stopped/i>).
You can use the following variables: C<%{id}>, C<%{state}>

=item B<--critical-service-status>

Define the conditions to match for the status to be CRITICAL (default: C<%{state} =~ /Allocated|Failed/i>).
You can use the following variables: C<%{id}>, C<%{state}>

=item B<--warning-service-active-operations>

Threshold.

=item B<--critical-service-active-operations>

Threshold.

=item B<--warning-service-connections>

Threshold.

=item B<--critical-service-connections>

Threshold.

=item B<--warning-service-failed-auths>

Threshold.

=item B<--critical-service-failed-auths>

Threshold.

=item B<--warning-service-router-queries>

Threshold.

=item B<--critical-service-router-queries>

Threshold.

=item B<--warning-service-total-connections>

Threshold.

=item B<--critical-service-total-connections>

Threshold.

=back

=cut
