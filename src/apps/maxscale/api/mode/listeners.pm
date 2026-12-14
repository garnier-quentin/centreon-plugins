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

package apps::maxscale::api::mode::listeners;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);

sub prefix_listener_output {
    my ($self, %options) = @_;

    return sprintf(
        "listener '%s' ",
        $options{instance_value}->{id}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL, prefix_output => 'Number of listeners ' },
        { name => 'listeners', type => COUNTER_TYPE_INSTANCE, cb_prefix_output => 'prefix_listener_output', message_multiple => 'All listeners are ok' }
    ];

    $self->{maps_counters}->{global} = [
        {   label => 'listeners-detected', display_ok => 0, nlabel => 'listeners.detected.count',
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

    $self->{maps_counters}->{listeners} = [
        {
            label => 'listener-status',
            type => COUNTER_KIND_TEXT,
            unknown_default  => '%{state} =~ /Unknown/i',
            warning_default  => '%{state} =~ /Stopped/i',
            critical_default => '%{state} =~ /Failed/i',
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
}

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options, force_new_perfdata => 1);
    bless $self, $class;

    $options{options}->add_options(arguments => {
        'include-id:s' => { name => 'include_id',  default => '' },
        'exclude-id:s' => { name => 'exclude_id',  default => '' }
    });

    return $self;
}

sub manage_selection {
    my ($self, %options) = @_;

    my $listeners = $options{custom}->get_listeners();

    $self->{global} = { detected => 0 };
    $self->{listeners} = {};
    foreach my $listener (@$listeners) {
        next if is_excluded($listener->{id}, $self->{option_results}->{include_id}, $self->{option_results}->{exclude_id});

        $self->{listeners}->{ $listener->{id} } = {
            id    => $listener->{id},
            state => $listener->{attributes}->{state}
        };

        $self->{global}->{detected}++;
    }
}

sub disco_format {
    my ($self, %options) = @_;

    $self->{output}->add_disco_format(elements => ['id', 'state']);
}

sub disco_show {
    my ($self, %options) = @_;

    $self->manage_selection(%options);
    foreach (values %{$self->{listeners}}) {
        $self->{output}->add_disco_entry(%$_);
    }
}

1;

__END__

=head1 MODE

Check listeners.

=over 8

=item B<--include-id>

Include listener IDs (regexp).

=item B<--exclude-id>

Exclude listener IDs (regexp).

=item B<--warning-listeners-detected>

Threshold.

=item B<--critical-listeners-detected>

Threshold.

=item B<--unknown-listener-status>

Define the conditions to match for the status to be UNKNOWN (default: C<%{state} =~ /Unknown/i>).
You can use the following variables: C<%{name}>, C<%{state}>

=item B<--warning-listener-status>

Define the conditions to match for the status to be WARNING (default: C<%{state} =~ /Stopped/i>).
You can use the following variables: C<%{name}>, C<%{state}>

=item B<--critical-listener-status>

Define the conditions to match for the status to be CRITICAL (default: C<%{state} =~ /Failed/i>).
You can use the following variables: C<%{name}>, C<%{state}>

=back

=cut
