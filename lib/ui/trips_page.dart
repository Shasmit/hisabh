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

    return StatementPage(
      title: 'Trips',
      caption: 'Shared spending and advances.',
      action: PageAction(
        label: 'Plan a trip',
        onPressed: () => _newTrip(context),
      ),
      children: [
        if (trips.isEmpty)
          const EmptyState(
            title: 'No trips yet',
            message:
                'Plan one here: who is in, who is a maybe, what everyone has '
                'put in so far, and what it has gone on.',
          ),
        if (open.isNotEmpty)
          StatementSection(
            title: 'On the go',
            divider: closed.isNotEmpty,
            child: _list(open),
          ),
        if (closed.isNotEmpty)
          StatementSection(
            title: 'Done',
            subtitle: 'Closed trips, kept so the numbers stay lookable',
            divider: false,
            child: _list(closed),
          ),
      ],
    );
  }

  Widget _list(List<Trip> trips) => Column(
    children: [
      const Divider(),
      for (final t in trips) _TripCard(trip: t),
    ],
  );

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(trip.name, style: context.text.titleLarge)),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: context.colors.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            _when(context),
            style: context.text.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 5),
          _people(context, state, going, maybes),
          const SizedBox(height: 14),
          FigureColumns(
            children: [
              StatTile(label: 'Raised', value: context.money(trip.raised)),
              StatTile(label: 'Spent', value: context.money(trip.spent)),
              StatTile(
                label: trip.inHand < -0.004 ? 'Overspent' : 'In hand',
                value: context.money(trip.inHand),
                color: trip.inHand < -0.004 ? s.negative : null,
              ),
            ],
          ),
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
    return Text(
      '${pluralize(going, 'person', 'people')} in'
      '${maybes > 0 ? ', $maybes maybe' : ''} · '
      '$names${more > 0 ? ' +$more' : ''}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    );
  }
}
