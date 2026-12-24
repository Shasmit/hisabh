import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'trip_detail_page.dart';
import 'trip_editor.dart';
import 'widgets/common.dart';

/// Every trip, open ones first. Each card is the two numbers that matter at a
/// glance — what has come in and what has gone out — and who is on it.
class TripsPage extends StatelessWidget {
  const TripsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final trips = state.trips;
    final open = trips.where((t) => !t.closed).toList();
    final closed = trips.where((t) => t.closed).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Trips')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'trips-fab',
        onPressed: () => _newTrip(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Plan a trip'),
        elevation: 0,
      ),
      body: trips.isEmpty
          ? EmptyState(
              icon: Icons.luggage_rounded,
              title: 'No trips yet',
              message:
                  'Plan one here: who is in, who is a maybe, what everyone has '
                  'put in so far, and what it has gone on.',
              action: FilledButton.icon(
                onPressed: () => _newTrip(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Plan a trip'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                for (final t in open) ...[
                  _TripCard(trip: t),
                  const SizedBox(height: 10),
                ],
                if (closed.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const SectionHeader(
                    title: 'Done',
                    subtitle: 'Closed trips, kept so the numbers stay lookable',
                  ),
                  for (final t in closed) ...[
                    _TripCard(trip: t),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
    );
  }

  Future<void> _newTrip(BuildContext context) async {
    final trip = await showTripEditor(context);
    if (trip == null || !context.mounted) return;
    // Straight into the trip: the next thing anyone does after naming one is
    // add people to it.
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => TripDetailPage(tripId: trip.id)),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = context.semantic;
    final going = trip.going.length;
    final maybes = trip.maybes.length;

    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TripDetailPage(tripId: trip.id),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color:
                      (trip.closed
                              ? context.colors.onSurfaceVariant
                              : context.colors.primary)
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  trip.closed ? Icons.check_rounded : Icons.luggage_rounded,
                  size: 22,
                  color: trip.closed
                      ? context.colors.onSurfaceVariant
                      : context.colors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(trip.name, style: context.text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      _when(context),
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: context.colors.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _figure(
                  context,
                  'Raised',
                  context.money(trip.raised),
                  s.positive,
                ),
              ),
              Expanded(
                child: _figure(
                  context,
                  'Spent',
                  context.money(trip.spent),
                  s.negative,
                ),
              ),
              Expanded(
                child: _figure(
                  context,
                  'In hand',
                  context.money(trip.inHand),
                  trip.inHand < -0.004 ? s.negative : context.colors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _people(context, state, going, maybes),
        ],
      ),
    );
  }

  String _when(BuildContext context) {
    final start = trip.startDate;
    if (start == null) return 'No dates yet';
    final end = trip.endDate;
    if (end == null) return context.fullDate(start);
    return '${context.friendly(start)} – ${context.fullDate(end)}';
  }

  Widget _figure(BuildContext context, String label, String value, Color c) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: context.text.titleSmall?.copyWith(color: c).numeric,
          ),
        ],
      );

  Widget _people(BuildContext context, AppState state, int going, int maybes) {
    if (trip.members.isEmpty) {
      return Text(
        'Nobody on it yet',
        style: context.text.bodySmall?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      );
    }
    final names = trip.members
        .take(4)
        .map((m) => state.tripMemberName(m.friendId))
        .join(', ');
    final more = trip.members.length - 4;
    return Row(
      children: [
        Icon(
          Icons.groups_rounded,
          size: 15,
          color: context.colors.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${pluralize(going, 'person', 'people')} in'
            '${maybes > 0 ? ', $maybes maybe' : ''} · '
            '$names${more > 0 ? ' +$more' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
