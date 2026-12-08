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

package apps::instatus::api::mode::components;

use base qw(centreon::plugins::templates::counter);

use strict;
use warnings;
use centreon::plugins::constants qw(:counters);
use centreon::plugins::misc qw(is_excluded value_of);
use centreon::plugins::templates::catalog_functions qw(catalog_status_threshold_ng);

sub prefix_component_output {
    my ($self, %options) = @_;

    return sprintf(
        "Component '%s' %s",
        $options{instance_value}->{name},
        $options{instance_value}->{breadcrumb} ne $options{instance_value}->{name} ? "[breadcrumb: $options{instance_value}->{breadcrumb}] " : ''
    );
}

sub set_counters {
    my ($self, %options) = @_;

    $self->{maps_counters_type} = [
        {
            name             => 'components',
            type             => COUNTER_TYPE_INSTANCE,
            cb_prefix_output => 'prefix_component_output',
            message_multiple => 'All components are ok',
            sort_attribute => [  'breadcrumb' ]
        }
    ];

    $self->{maps_counters}->{components} = [
        {
            label            => 'status',
            type             => COUNTER_KIND_TEXT,
            unknown_default  => '%{status} =~ /unknown/',
            warning_default  => '%{status} =~ /degraded performance|partial outage/',
            critical_default => '%{status} =~ /major outage/',
            set              => {
                key_values                     => [ { name => 'status' }, { name => 'name' }, { name => 'breadcrumb' } ],
                output_template                => 'status: %s',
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
        'include-id:s'           => { name => 'include_id',    default => '' },
        'exclude-id:s'           => { name => 'exclude_id',    default => '' },
        'include-name:s'         => { name => 'include_name',  default => '' },
        'exclude-name:s'         => { name => 'exclude_name',  default => '' },
        'breadcrumb-separator:s' => { name => 'breadcrumb_separator',  default => '/' }
    });

    return $self;
}

sub manage_selection {
    my ($self, %options) = @_;

    my $map_status = {
        UNKNOWN             => 'unknown',
        OPERATIONAL         => 'operational',
        UNDERMAINTENANCE    => 'under maintenance',
        DEGRADEDPERFORMANCE => 'degraded performance',
        PARTIALOUTAGE       => 'partial outage',
        MAJOROUTAGE         => 'major outage'
    };

    my $components = $options{custom}->get_components();

    my @stack = map { [ $_, 0, $_->{name} ] }
        reverse sort { $a->{order} <=> $b->{order} } @$components;
    while (my $item = pop @stack) {
        my ($component, $depth, $breadcrumb) = @$item;

        push @stack, map { [ $_, $depth + 1, "$breadcrumb" . $self->{option_results}->{breadcrumb_separator} . "$_->{name}" ] }
            reverse sort { $a->{order} <=> $b->{order} } @{ $component->{children} // [] };
            
        next if is_excluded($component->{id}, $self->{option_results}->{include_id}, $self->{option_results}->{exclude_id}, output => $self->{output});
        next if is_excluded($component->{name}, $self->{option_results}->{include_name}, $self->{option_results}->{exclude_name}, output => $self->{output});

        # The authenticated API documents an empty status value.
        my $status = value_of($component, '->{status}') || 'UNKNOWN';
        $status = $map_status->{$status};

        $self->{components}->{ $component->{id} } = {
            id         => $component->{id},
            name       => $component->{name},
            breadcrumb => $breadcrumb,
            status     => $status
        };
    }

    $self->{output}->option_exit(short_msg => 'No component found.')
        if (!keys %{$self->{components}} && !$self->{output}->is_disco_show());
}

sub disco_format {
    my ($self, %options) = @_;

    $self->{output}->add_disco_format(elements => ['id', 'name', 'breadcrumb', 'status']);
}

sub disco_show {
    my ($self, %options) = @_;

    $self->manage_selection(%options);
    foreach my $component (sort { $a->{breadcrumb} cmp $b->{breadcrumb} || $a->{name} cmp $b->{name} } values %{$self->{components}}) {
        $self->{output}->add_disco_entry(
            id         => $component->{id},
            name       => $component->{name},
            breadcrumb => $component->{breadcrumb},
            status     => $component->{status}
        );
    }
}

1;

__END__

=head1 MODE

Check the status of Instatus components.
This mode also supports service discovery (C<--disco-format>, C<--disco-show>).

=over 8

=item B<--include-id>

Filter components by ID (regular expression).

=item B<--exclude-id>

Exclude components by ID (regular expression).

=item B<--include-name>

Filter components by name (regular expression).

=item B<--exclude-name>

Exclude components by name (regular expression).

=item B<--breadcrumb-separator>

Define breadcrumb separator (default: C</>).

=item B<--unknown-status>

Define the conditions to match for the status to be UNKNOWN (default: C<'%{status} =~ /unknown/'>).
You can use the following variables: C<%{status}>, C<%{name}>, C<%{breadcrumb}>.

=item B<--warning-status>

Define the conditions to match for the status to be WARNING (default: C<'%{status} =~ /degraded performance|partial outage/'>).
You can use the following variables: C<%{status}>, C<%{name}>, C<%{breadcrumb}>.

=item B<--critical-status>

Define the conditions to match for the status to be CRITICAL (default: C<'%{status} =~ /major outage/'>).
You can use the following variables: C<%{status}>, C<%{name}>, C<%{breadcrumb}>.

=back

=cut
