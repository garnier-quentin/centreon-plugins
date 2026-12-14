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

package apps::maxscale::api::mode::threads;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);
use Digest::SHA qw(sha256_hex);

sub thread_long_output {
    my ($self, %options) = @_;

    return sprintf(
        "checking thread '%s'",
        $options{instance_value}->{id}
    );
}

sub prefix_thread_output {
    my ($self, %options) = @_;

    return sprintf(
        "thread '%s' ",
        $options{instance_value}->{id}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL, prefix_output => 'Number of threads ' },
        {
            name => 'threads', type => COUNTER_TYPE_MULTIPLE, cb_prefix_output => 'prefix_threads_output', cb_long_output => 'thread_long_output', indent_long_output => '    ', message_multiple => 'All threads are ok',
            group => [
                { name => 'status', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } },
                { name => 'load', type => COUNTER_MULTIPLE_INSTANCE, prefix_output => 'load ', skipped_code => { NO_VALUE() => 1 } },
                { name => 'descriptors', type => COUNTER_MULTIPLE_INSTANCE, prefix_output => 'descriptors ', skipped_code => { NO_VALUE() => 1 } },
                { name => 'anomaly', type => COUNTER_MULTIPLE_INSTANCE, skipped_code => { NO_VALUE() => 1 } }
            ]
        }
    ];

    $self->{maps_counters}->{global} = [
        {   label => 'threads-detected', display_ok => 0, nlabel => 'threads.detected.count',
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
            label => 'thread-status',
            type => COUNTER_KIND_TEXT,
            warning_default  => '%{state} =~ /Draining|Dormant/i',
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

    $self->{maps_counters}->{load} = [
        { label => 'thread-load-1h', nlabel => 'thread.load.1h.percentage', set => {
                key_values => [ { name => 'load1h' }, { name => 'id' } ],
                output_template => '1hour: %s',
                perfdatas => [
                    { template => '%s', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'thread-load-1m', nlabel => 'thread.load.1m.percentage', set => {
                key_values => [ { name => 'load1m' }, { name => 'id' } ],
                output_template => '1min: %s %%',
                perfdatas => [
                    { template => '%s', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'thread-load-1s', nlabel => 'thread.load.1s.percentage', set => {
                key_values => [ { name => 'load1s' }, { name => 'id' } ],
                output_template => '1sec: %s %%',
                perfdatas => [
                    { template => '%s', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        }
    ];

    $self->{maps_counters}->{descriptors} = [
        { label => 'thread-descriptors-current', nlabel => 'thread.descriptors.current.count', set => {
                key_values => [  { name => 'current' }, { name => 'id' } ],
                output_template => 'current: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'thread-descriptors-total', nlabel => 'thread.descriptors.total.count', set => {
                key_values => [  { name => 'total', diff => 1 }, { name => 'id' } ],
                output_template => 'total: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        }
    ];

    $self->{maps_counters}->{anomaly} = [
        { label => 'thread-errors', nlabel => 'thread.errors.count', set => {
                key_values => [  { name => 'errors', diff => 1 }, { name => 'id' } ],
                output_template => 'errors: %s',
                perfdatas => [
                    { template => '%d', min => 0, label_extra_instance => 1, instance_use => 'id' }
                ]
            }
        },
        { label => 'thread-hangups', nlabel => 'thread.hangups.count', set => {
                key_values => [  { name => 'hangups', diff => 1 }, { name => 'id' } ],
                output_template => 'hangups: %s',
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

    my $threads = $options{custom}->get_threads();

    $self->{global} = { detected => 0 };
    $self->{threads} = {};
    foreach my $thread (@$threads) {
        next if is_excluded($thread->{id}, $self->{option_results}->{include_id}, $self->{option_results}->{exclude_id});

        $self->{threads}->{ $thread->{id} } = {
            id => $thread->{id},
            status => {
                id    => $thread->{id},
                state => $thread->{attributes}->{stats}->{state}
            },
            load => {
                id     => $thread->{id},
                load1h => $thread->{attributes}->{stats}->{load}->{last_hour},
                load1m => $thread->{attributes}->{stats}->{load}->{last_minute},
                load1s => $thread->{attributes}->{stats}->{load}->{last_second}
            },
            anomaly => {
                id      => $thread->{id},
                hangups => $thread->{attributes}->{stats}->{hangups},
                errors  => $thread->{attributes}->{stats}->{errors}
            },
            descriptors => {
                id      => $thread->{id},
                current => $thread->{attributes}->{stats}->{current_descriptors},
                total   => $thread->{attributes}->{stats}->{total_descriptors}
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
    foreach (values %{$self->{threads}}) {
        $self->{output}->add_disco_entry(%{$_->{status}});
    }
}

1;

__END__

=head1 MODE

Check threads.

=over 8

=item B<--include-id>

Include thread IDs (regexp).

=item B<--exclude-id>

Exclude thread IDs (regexp).

=item B<--warning-threads-detected>

Threshold.

=item B<--critical-threads-detected>

Threshold.

=item B<--unknown-thread-status>

Define the conditions to match for the status to be UNKNOWN.
You can use the following variables: C<%{id}>, C<%{state}>

=item B<--warning-thread-status>

Define the conditions to match for the status to be WARNING (default: C<%{state} =~ /Draining|Dormant/i>).
You can use the following variables: C<%{id}>, C<%{state}>

=item B<--critical-thread-status>

Define the conditions to match for the status to be CRITICAL.
You can use the following variables: C<%{id}>, C<%{state}>

=item B<--warning-thread-load-1h>

Threshold.

=item B<--critical-thread-load-1h>

Threshold.

=item B<--warning-thread-load-1m>

Threshold.

=item B<--critical-thread-load-1m>

Threshold.

=item B<--warning-thread-load-1s>

Threshold.

=item B<--critical-thread-load-1s>

Threshold.

=item B<--warning-thread-descriptors-current>

Threshold.

=item B<--critical-thread-descriptors-current>

Threshold.

=item B<--warning-thread-descriptors-total>

Threshold.

=item B<--critical-thread-descriptors-total>

Threshold.

=item B<--warning-thread-errors>

Threshold.

=item B<--critical-thread-errors>

Threshold.

=item B<--warning-thread-hangups>

Threshold.

=item B<--critical-thread-hangups>

Threshold.

=back

=cut
