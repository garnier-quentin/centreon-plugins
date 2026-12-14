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
        { label => 'backend-replication-lag', nlabel => 'backend.replication.lag.seconds', set => {
                key_values => [  { name => 'lag' }, { name => 'name' } ],
                output_template => 'replication lag: %s s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'name' }
                ]
            }
        }
    ];
 
    $self->{maps_counters}->{stats} = [
        { label => 'backend-connections', nlabel => 'backend.connections.count', set => {
                key_values => [  { name => 'connections' }, { name => 'name' } ],
                output_template => 'connections: %s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'name' }
                ]
            }
        },
        { label => 'backend-total-connections', nlabel => 'backend.connections.total.count', set => {
                key_values => [  { name => 'total_connections', diff => 1 }, { name => 'name' } ],
                output_template => 'total connections: %s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'name' }
                ]
            }
        },
        { label => 'backend-active-operations', nlabel => 'backend.operations.active.count', set => {
                key_values => [  { name => 'active_operations' }, { name => 'name' } ],
                output_template => 'active operations: %s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'name' }
                ]
            }
        },
        { label => 'backend-failed-auths', nlabel => 'backend.auths.failed.count', set => {
                key_values => [  { name => 'failed_auths', diff => 1 }, { name => 'name' } ],
                output_template => 'failed auths: %s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'name' }
                ]
            }
        },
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
        next if is_excluded($backend->{attributes}->{name}, $self->{option_results}->{include_name}, $self->{option_results}->{exclude_name});

        $self->{services}->{ $backend->{attributes}->{name} } = {
            name => $backend->{attributes}->{name},
            status => {
                name   => $backend->{attributes}->{name},
                nodeId => $backend->{attributes}->{node_id},
                health => $health,
                role   => $role,
                admin  => $admin,
                flags  => $flags
            },
            replication => {
                name => $backend->{attributes}->{name},
                lag  => $backend->{attributes}->{replication_lag}
            },
            uptime => {
                name   => $backend->{attributes}->{name},
                uptime => $backend->{attributes}->{uptime}
            },
            stats => {
                name              => $backend->{attributes}->{name},
                failed_auths      => $backend->{attributes}->{statistics}->{failed_auths},
                active_operations => $backend->{attributes}->{statistics}->{active_operations},
                total_connections => $backend->{attributes}->{statistics}->{total_connections},
                connections       => $backend->{attributes}->{statistics}->{connections}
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

=item B<--warning-backend-active-operations>

Threshold.

=item B<--critical-backend-active-operations>

Threshold.

=item B<--warning-backend-connections>

Threshold.

=item B<--critical-backend-connections>

Threshold.

=item B<--warning-backend-failed-auths>

Threshold.

=item B<--critical-backend-failed-auths>

Threshold.

=item B<--warning-backend-replication-lag>

Threshold.

=item B<--critical-backend-replication-lag>

Threshold.

=item B<--warning-backend-totalt-connections>

Threshold.

=item B<--critical-backend-total-connections>

Threshold.

=item B<--warning-backend-uptime>

Threshold.

=item B<--critical-backend-uptime>

Threshold.

=back

=cut
