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

package apps::maxscale::api::mode::backends;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded change_seconds/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);
use POSIX;
use Digest::SHA qw(sha256_hex);

my $unitdiv = { s => 1, w => 604800, d => 86400, h => 3600, m => 60 };
my $unitdiv_long = { s => 'seconds', w => 'weeks', d => 'days', h => 'hours', m => 'minutes' };

sub custom_uptime_output {
    my ($self, %options) = @_;

    return sprintf(
        'uptime is: %s',
        change_seconds(value => $self->{result_values}->{uptime}, start => 'd')
    );
}

sub custom_uptime_perfdata {
    my ($self, %options) = @_;

    $self->{output}->perfdata_add(
        nlabel => $self->{nlabel} . '.' . $unitdiv_long->{ $self->{instance_mode}->{option_results}->{unit} },
        unit => $self->{instance_mode}->{option_results}->{unit},
        instances => [$self->{result_values}->{name}],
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

sub backend_long_output {
    my ($self, %options) = @_;

    return sprintf(
        "checking backend '%s'",
        $options{instance_value}->{name}
    );
}

sub prefix_backend_output {
    my ($self, %options) = @_;

    return sprintf(
        "backend '%s' ",
        $options{instance_value}->{name}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL, prefix_output => 'Number of backends ' },
        {
            name => 'backends', type => COUNTER_TYPE_MULTIPLE, cb_prefix_output => 'prefix_backend_output', cb_long_output => 'backend_long_output', indent_long_output => '    ', message_multiple => 'All backends are ok',
            group => [
                { name => 'status', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } },
                { name => 'replication', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } },
                { name => 'uptime', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } },
                { name => 'stats', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } }
            ]
        }
    ];

    $self->{maps_counters}->{global} = [
        {   label => 'backends-detected', display_ok => 0, nlabel => 'backends.detected.count',
            unknown_default => '@0',
            set => {
                key_values => [ { name => 'detected' } ],
                output_template => 'detected: %s',
                perfdatas => [
                    { template => '%s', min => 0 }
                ]
            }
        },
        {   label => 'backends-master-detected', display_ok => 0, nlabel => 'backends.master.detected.count',
            set => {
                key_values => [ { name => 'master' } ],
                output_template => 'master: %s',
                perfdatas => [
                    { template => '%s', min => 0 }
                ]
            }
        }
    ];

    $self->{maps_counters}->{status} = [
        {
            label => 'backend-status',
            type => COUNTER_KIND_TEXT,
            warning_default  => '%{flags} =~ /Need DNS lookup/ or (%{health} =~ /Running/ and %{role} =~ /unknown/)',
            critical_default => '%{health} =~ /Down/ or %{flags} =~ /Auth Error/',
            set => {
                key_values => [
                    { name => 'health' }, { name => 'role' },
                    { name => 'admin' }, { name => 'flags' }, { name => 'name' }
                ],
                output_template => 'health: %{health} [role: %{role}] [admin: %{admin}] [flags: %{flags}]',
                closure_custom_perfdata => sub { return 0; },
                closure_custom_threshold_check => \&catalog_status_threshold_ng
            }
        }
    ];

    $self->{maps_counters}->{replication} = [
        { label => 'backend-replication-lag', nlabel => 'backend.replication.lag.seconds', set => {
                key_values => [  { name => 'lag' }, { name => 'name' } ],
                output_template => 'replication lag: %s s',
                perfdatas => [
                    { template => '%d', unit => 's', min => 0, label_extra_instance => 1, instance_use => 'name' }
                ]
            }
        }
    ];

    $self->{maps_counters}->{uptime} = [
        { label => 'backend-uptime', nlabel => 'backend.uptime', set => {
                key_values => [ { name => 'uptime' }, { name => 'name' } ],
                closure_custom_output => $self->can('custom_uptime_output'),
                closure_custom_perfdata => $self->can('custom_uptime_perfdata'),
                closure_custom_threshold_check => $self->can('custom_uptime_threshold')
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
        'include-name:s'    => { name => 'include_name',  default => '' },
        'exclude-name:s'    => { name => 'exclude_name',  default => '' },
        'include-node-id:s' => { name => 'include_node_id',  default => '' },
        'exclude-node-id:s' => { name => 'exclude_node_id',  default => '' },
        'unit:s'            => { name => 'unit', default => 's' }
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

sub build_attr_state {
    my ($self, %options) = @_;

    my $attr = [];
    foreach my $status (@{$options{status}}) {
        push @$attr, $status if ($options{state} =~ /$status/i);
    }

    $attr = join(', ', @$attr);
    $attr = $options{default} if ($attr eq '');
    return $attr;
}

sub manage_selection {
    my ($self, %options) = @_;

    my $backends = $options{custom}->get_servers();

    $self->{global} = { detected => 0, master => 0 };
    $self->{backends} = {};
    foreach my $backend (@$backends) {
        next if is_excluded($backend->{attributes}->{name}, $self->{option_results}->{include_name}, $self->{option_results}->{exclude_name});
        next if is_excluded($backend->{attributes}->{node_id}, $self->{option_results}->{include_node_id}, $self->{option_results}->{exclude_node_id});

        my $health = $self->build_attr_state(default => 'unknown', status => ['Running', 'Down'], state => $backend->{attributes}->{state});
        my $role = $self->build_attr_state(default => 'unknown', status => ['Master', 'Relay Master', 'Slave', 'Binlog Relay', 'Synced'], state => $backend->{attributes}->{state});
        my $admin = $self->build_attr_state(default => '-', status => ['Maintenance', 'Draining', 'Drained'], state => $backend->{attributes}->{state});
        my $flags = $self->build_attr_state(default => '-', status => ['Auth Error', 'Need DNS lookup'], state => $backend->{attributes}->{state});

        $self->{backends}->{ $backend->{attributes}->{name} } = {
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
        $self->{global}->{master}++ if ($role =~ /Master/i);
    }

     $self->{cache_name} = 'maxscale_' . $self->{mode} . '_' . $options{custom}->get_connection_info() . '_' .
        sha256_hex(
            ($self->{option_results}->{filter_counters} // 'all') .
            ($self->{option_results}->{include_name}) .
            ($self->{option_results}->{exclude_name}) .
            ($self->{option_results}->{include_node_id}) .
            ($self->{option_results}->{exclude_node_id})
        );
}

sub disco_format {
    my ($self, %options) = @_;

    $self->{output}->add_disco_format(elements => ['name', 'nodeId', 'health', 'role', 'admin', 'flags']);
}

sub disco_show {
    my ($self, %options) = @_;

    $self->manage_selection(%options);
    foreach (values %{$self->{backends}}) {
        $self->{output}->add_disco_entry(%{$_->{status}});
    }
}

1;

__END__

=head1 MODE

Check backends.

=over 8

=item B<--include-name>

Include backend names (regexp).

=item B<--exclude-name>

Exclude backend names (regexp).

=item B<--include-node-id>

Include backend node IDs (regexp).

=item B<--exclude-node-id>

Exclude backend node IDs (regexp).

=item B<--unit>

Select the time unit for uptime thresholds. May be C<s> for seconds, C<m> for minutes, C<h> for hours, C<d> for days, C<w> for weeks (default: C<s>).

=item B<--warning-backends-detected>

Threshold.

=item B<--critical-backends-detected>

Threshold.

=item B<--warning-backends-master-detected>

Threshold.

=item B<--critical-backends-master-detected>

Threshold.

=item B<--unknown-backend-status>

Define the conditions to match for the status to be UNKNOWN.
You can use the following variables: C<%{name}>, C<%{admin}>, C<%{role}>, C<%{health}>, C<%{flags}>

=item B<--warning-backend-status>

Define the conditions to match for the status to be WARNING (default: C<%{flags} =~ /Need DNS lookup/ or (%{health} =~ /Running/ and %{role} =~ /unknown/)>).
You can use the following variables:  C<%{name}>, C<%{admin}>, C<%{role}>, C<%{health}>, C<%{flags}>

=item B<--critical-backend-status>

Define the conditions to match for the status to be CRITICAL (default: C<%{health} =~ /Down/ or %{flags} =~ /Auth Error/>).
You can use the following variables:  C<%{name}>, C<%{admin}>, C<%{role}>, C<%{health}>, C<%{flags}>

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
