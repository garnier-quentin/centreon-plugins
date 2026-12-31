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

package apps::thales::safecore::ems::mode::ntp;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters :values);
use centreon::plugins::misc qw/is_excluded/;
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);

sub custom_metric_perfdata {
    my ($self, %options) = @_;

    if ($self->{result_values}->{status} !~ /^sync$/) {
        $self->{output}->perfdata_add(
            nlabel => $self->{nlabel},
            unit => 'ms',
            instances => $self->{result_values}->{source},
            value => $self->{result_values}->{ $self->{key_values}->[0]->{name} },,
            min => 0
        );
    } else {
        $self->{output}->perfdata_add(
            nlabel => $self->{nlabel},
            unit => 'ms',
            instances =>  $self->{result_values}->{source},
            value => $self->{result_values}->{ $self->{key_values}->[0]->{name} },,
            warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning-' . $self->{thlabel}),
            critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical-' . $self->{thlabel}),
            min => 0
        );
    }
}

sub custom_metric_threshold {
    my ($self, %options) = @_;

    return 'ok' if ($self->{result_values}->{status} !~ /^sync$/);

    return $self->{perfdata}->threshold_check(value => $self->{result_values}->{ $self->{key_values}->[0]->{name} },, threshold => [ { label => 'critical-' . $self->{thlabel}, exit_litteral => 'critical' }, { label => 'warning-'. $self->{thlabel}, exit_litteral => 'warning' } ]);
}

sub prefix_peer_output {
    my ($self, %options) = @_;

    return sprintf(
        "peer '%s' ",
        $options{instance_value}->{source}
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        { name => 'global', type => COUNTER_TYPE_GLOBAL, prefix_output => 'Number of peers ' },
        { name => 'peers', type => COUNTER_TYPE_INSTANCE, cb_prefix_output => 'prefix_peer_output', message_multiple => 'All peers are ok' }
    ];

    $self->{maps_counters}->{global} = [
        {   label => 'ntp-peers-detected', display_ok => 0, nlabel => 'ntp.peers.detected.count',
            unknown_default => '@0',
            set => {
                key_values => [ { name => 'detected' } ],
                output_template => 'detected: %s',
                perfdatas => [
                    { template => '%s', min => 0 }
                ]
            }
        },
        {   label => 'ntp-peers-synced', nlabel => 'ntp.peers.synced.count',
            critical_default => '@0',
            set => {
                key_values => [ { name => 'synced' } ],
                output_template => 'synced: %s',
                perfdatas => [
                    { template => '%s', min => 0 }
                ]
            }
        }
    ];

    $self->{maps_counters}->{peers} = [
        { label => 'ntp-peer-offset', nlabel => 'ntp.peer.time.offset.milliseconds', set => {
                key_values => [ { name => 'offset' }, { name => 'status' }, { name => 'source' } ],
                output_template => 'offset: %s ms',
                closure_custom_threshold_check => $self->can('custom_metric_threshold'),
                closure_custom_perfdata => $self->can('custom_metric_perfdata'),
                perfdatas => [
                    { template => '%s', min => 0, unit => 'ms', label_extra_instance => 1 }
                ]
            }
        },
        { label => 'ntp-peer-margin', nlabel => 'ntp.peer.time.margin.milliseconds', set => {
                key_values => [ { name => 'margin' }, { name => 'status' }, { name => 'source' } ],
                output_template => 'margin: %s ms',
                closure_custom_threshold_check => $self->can('custom_metric_threshold'),
                closure_custom_perfdata => $self->can('custom_metric_perfdata'),
                perfdatas => [
                    { template => '%s', min => 0, unit => 'ms', label_extra_instance => 1 }
                ]
            }
        }
    ];
}


sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options, force_new_perfdata => 1);
    bless $self, $class;

    $options{options}->add_options(arguments => {
        'include-source:s' => { name => 'include_source',  default => '' },
        'exclude-source:s' => { name => 'exclude_source',  default => '' }
    });

    return $self;
}

sub manage_selection {
    my ($self, %options) = @_;

    my $ntp = $options{custom}->get_ems_ntp_servers_status();

    #format:
    #sync 192.168.219.251 -1069ms 32ms

    $self->{global} = { detected => 0, synced => 0 };
    $self->{peers} = {};
    foreach my $line (split(/\n/, $ntp)) {
        my ($status, $source, $offset, $margin) = split(/\s+/, $line);
        next if (!defined($source));

        next if is_excluded($source, $self->{option_results}->{include_source}, $self->{option_results}->{exclude_source});

        $offset =~ s/[a-zA-Z]+//g;
        $margin =~ s/[a-zA-Z]+//g;

        $self->{peers}->{$source} = {
            source => $source,
            status => $status,
            offset => $offset,
            margin => $margin
        };

        $self->{global}->{detected}++;
        $self->{global}->{synced}++ if ($status eq 'sync');
    }
}

1;

__END__

=head1 MODE

Check EMS NTP status.

=over 8

=item B<--include-source>

Include NTP sources (regexp).

=item B<--exclude-source>

Exclude NTP sources (regexp).

=item B<--warning-ntp-peers-detected>

Threshold.

=item B<--critical-ntp-peers-detected>

Threshold.

=item B<--warning-ntp-peers-synced>

Threshold.

=item B<--critical-ntp-peers-synced>

Threshold.

=item B<--warning-ntp-peer-offset>

Threshold.

=item B<--critical-ntp-peer-offset>

Threshold.

=item B<--warning-ntp-peer-margin>

Threshold.

=item B<--critical-ntp-peer-margin>

Threshold.

=back

=cut
