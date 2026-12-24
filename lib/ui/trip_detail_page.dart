import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'trip_editor.dart';
import 'trip_sheets.dart';
import 'widgets/common.dart';
import 'widgets/confirm_sheet.dart';

/// One trip: the pool at a glance, who is on it and where each of them
/// stands, what has been paid in, and what it has gone on.
class TripDetailPage extends StatelessWidget {
  const TripDetailPage({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final trip = state.tripById(tripId);
    if (trip == null) {
      return const Scaffold(body: Center(child: Text('Trip not found')));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(trip.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'edit':
                  await showTripEditor(context, trip: trip);
                case 'close':
                  await state.updateTrip(trip.copyWith(closed: !trip.closed));
                case 'delete':
                  await _confirmDelete(context, state, trip);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit trip')),
              PopupMenuItem(
                value: 'close',
                child: Text(trip.closed ? 'Reopen trip' : 'Mark as done'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('Delete trip')),
            ],
          ),
        ],
      ),
      floatingActionButton: trip.closed
          ? null
          : FloatingActionButton.extended(
              heroTag: 'trip-detail-fab',
              onPressed: () => _addMenu(context, trip),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
              elevation: 0,
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _PoolCard(trip: trip),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'People',
            subtitle: trip.members.isEmpty
                ? 'Nobody on it yet'
                : '${pluralize(trip.going.length, 'person', 'people')} in'
                      '${trip.maybes.isEmpty ? '' : ' · ${trip.maybes.length} maybe'}',
            action: trip.closed
                ? null
                : TextButton.icon(
                    onPressed: () => showTripMembersSheet(context, trip),
                    icon: const Icon(Icons.person_add_alt_rounded, size: 16),
                    label: const Text('Add people'),
                  ),
          ),
          if (trip.members.isEmpty)
            _hint(
              context,
              'Add the people who are in, or might be. Advances and shares '
              'hang off them.',
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final m in trip.members) ...[
                    _MemberRow(trip: trip, member: m),
                    if (m != trip.members.last)
                      Divider(color: context.semantic.subtleBorder, height: 1),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Advances',
            subtitle: trip.contributions.isEmpty
                ? 'Nothing paid in yet'
                : '${context.money(trip.raised)} raised',
            action: trip.closed || trip.members.isEmpty
                ? null
                : TextButton.icon(
                    onPressed: () => showTripContributionSheet(context, trip),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Record'),
                  ),
          ),
          if (trip.contributions.isEmpty)
            _hint(context, 'Each advance someone hands over goes here.')
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final c in trip.contributions) ...[
                    _ContributionRow(trip: trip, contribution: c),
                    if (c != trip.contributions.last)
                      Divider(color: context.semantic.subtleBorder, height: 1),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Spending',
            subtitle: trip.expenses.isEmpty
                ? 'Nothing spent yet'
                : '${context.money(trip.spent)} across '
                      '${pluralize(trip.expenses.length, 'thing')}',
            action: trip.closed
                ? null
                : TextButton.icon(
                    onPressed: () => showTripExpenseSheet(context, trip),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Record'),
                  ),
          ),
          if (trip.expenses.isEmpty)
            _hint(context, 'Jeep, hotel, food — whatever the trip paid for.')
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final e in trip.expenses) ...[
                    _ExpenseRow(trip: trip, expense: e),
                    if (e != trip.expenses.last)
                      Divider(color: context.semantic.subtleBorder, height: 1),
                  ],
                ],
              ),
            ),
          if (trip.note.isNotEmpty) ...[
            const SizedBox(height: 22),
            const SectionHeader(title: 'Notes'),
            AppCard(child: Text(trip.note, style: context.text.bodyMedium)),
          ],
        ],
      ),
    );
  }

  Widget _hint(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
    child: Text(
      text,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );

  Future<void> _addMenu(BuildContext context, Trip trip) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.savings_rounded),
              title: const Text('Advance paid in'),
              subtitle: const Text('Someone put money into the pool'),
              enabled: trip.members.isNotEmpty,
              onTap: () => Navigator.pop(c, 'in'),
            ),
            ListTile(
              leading: const Icon(Icons.shopping_bag_rounded),
              title: const Text('Spent on the trip'),
              subtitle: const Text('Something the trip paid for'),
              onTap: () => Navigator.pop(c, 'out'),
            ),
            ListTile(
              leading: const Icon(Icons.person_add_alt_rounded),
              title: const Text('People'),
              subtitle: const Text('Who is in, who is a maybe'),
              onTap: () => Navigator.pop(c, 'people'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'in':
        await showTripContributionSheet(context, trip);
      case 'out':
        await showTripExpenseSheet(context, trip);
      case 'people':
        await showTripMembersSheet(context, trip);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppState state,
    Trip trip,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'Delete ${trip.name}?',
      message:
          'The people, advances and spending on it all go. Nothing on the '
          'friends khata is touched. This cannot be undone.',
      confirmLabel: 'Delete',
      preview: Row(
        children: [
          Icon(Icons.luggage_rounded, color: context.colors.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(trip.name, style: context.text.titleSmall)),
          Text(
            '${context.money(trip.raised)} raised',
            style: context.text.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    if (!ok || !context.mounted) return;
    await state.deleteTrip(trip.id);
    if (context.mounted) Navigator.pop(context);
  }
}

/// The pool at a glance: what came in, what went out, what is left — and
/// what each person's slice comes to.
class _PoolCard extends StatelessWidget {
  const _PoolCard({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final s = context.semantic;
    final overdrawn = trip.inHand < -0.004;

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _when(context),
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (trip.closed)
                const BalancePill(text: 'Done', positive: true, neutral: true),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'In hand',
            style: context.text.labelLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${overdrawn ? '−' : ''}${context.money(trip.inHand.abs())}',
            style: context.text.displaySmall
                ?.copyWith(
                  color: overdrawn ? s.negative : context.colors.onSurface,
                )
                .numeric,
          ),
          if (overdrawn)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'The pool has spent more than it holds.',
                style: context.text.bodySmall?.copyWith(color: s.negative),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _stat(
                  context,
                  'Raised',
                  context.money(trip.raised),
                  s.positive,
                  Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _stat(
                  context,
                  'Spent',
                  context.money(trip.spent),
                  s.negative,
                  Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _stat(
                  context,
                  'Per head',
                  trip.going.isEmpty ? '—' : context.money(trip.perHead),
                  context.colors.onSurface,
                  Icons.person_rounded,
                  caption: trip.going.isEmpty
                      ? 'nobody in yet'
                      : 'across ${pluralize(trip.going.length, 'person', 'people')} in',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: trip.targetPerHead == null
                    ? _stat(
                        context,
                        'Advance each',
                        '—',
                        context.colors.onSurfaceVariant,
                        Icons.flag_outlined,
                        caption: 'no target set',
                      )
                    : _stat(
                        context,
                        'Still to collect',
                        context.money(trip.stillToCollect),
                        trip.stillToCollect > 0.004
                            ? s.warning
                            : context.colors.onSurface,
                        Icons.flag_rounded,
                        caption: '${context.money(trip.targetPerHead!)} each',
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _when(BuildContext context) {
    final start = trip.startDate;
    if (start == null) return 'No dates set';
    final end = trip.endDate;
    if (end == null) return context.fullDate(start);
    return '${context.fullDate(start)} – ${context.fullDate(end)}';
  }

  Widget _stat(
    BuildContext context,
    String label,
    String value,
    Color color,
    IconData icon, {
    String? caption,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: context.text.titleMedium?.copyWith(color: color).numeric,
            ),
          ),
          if (caption != null)
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// One person: what they have put in, what their share is, and whether they
/// are ahead or behind. Tapping the status flips In ↔ Maybe.
class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.trip, required this.member});

  final Trip trip;
  final TripMember member;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = context.semantic;
    final id = member.friendId;
    final friend = member.isSelf ? null : state.friendById(id);
    final name = state.tripMemberName(id);
    final putIn = trip.putInBy(id);
    final balance = trip.balanceOf(id);
    final paidUp = trip.hasPaidUp(id);

    final avatar = friend != null
        ? FriendAvatar(friend: friend, size: 40)
        : Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.person_rounded, color: context.colors.primary),
          );

    final String putInLine;
    if (member.isGoing) {
      putInLine = putIn <= 0
          ? 'Nothing put in yet'
          : '${context.money(putIn)} put in'
                '${trip.frontedBy(id) > 0 ? ' · ${context.money(trip.frontedBy(id))} fronted' : ''}';
    } else {
      putInLine = putIn > 0
          ? '${context.money(putIn)} put in · not counted until in'
          : 'Not counted until in';
    }

    // Two lines rather than a ListTile: the name and their standing share the
    // first, the status and what they have put in share the second. Spread
    // that way, a long name and a long figure each get most of a line instead
    // of fighting over one trailing slot on a 360-point phone.
    final showBalance = member.isGoing && trip.spent > 0;
    final balanceColor = balance < -0.004
        ? s.negative
        : balance > 0.004
        ? s.positive
        : context.colors.onSurfaceVariant;
    final balanceLabel = balance < -0.004
        ? 'to put in'
        : balance > 0.004
        ? 'to get back'
        : 'square';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          avatar,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyLarge,
                      ),
                    ),
                    if (paidUp) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.verified_rounded, size: 16, color: s.positive),
                    ],
                    if (showBalance) ...[
                      const SizedBox(width: 8),
                      const Spacer(),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${balance < -0.004
                                ? '−'
                                : balance > 0.004
                                ? '+'
                                : ''}'
                            '${context.money(balance.abs())}',
                            style: context.text.titleSmall
                                ?.copyWith(color: balanceColor)
                                .numeric,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _statusChip(context, state),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        putInLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (showBalance) ...[
                      const SizedBox(width: 8),
                      Text(
                        balanceLabel,
                        style: context.text.labelSmall?.copyWith(
                          color: balanceColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            padding: EdgeInsets.zero,
            iconSize: 20,
            style: IconButton.styleFrom(
              minimumSize: const Size(36, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            ),
            onSelected: (v) => _onMenu(context, state, v),
            itemBuilder: (_) => [
              if (!trip.closed)
                const PopupMenuItem(
                  value: 'advance',
                  child: Text('Record an advance'),
                ),
              if (!trip.closed)
                const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip(BuildContext context, AppState state) {
    final going = member.isGoing;
    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      labelPadding: EdgeInsets.zero,
      side: BorderSide(
        color: going
            ? context.semantic.positive.withValues(alpha: 0.5)
            : context.semantic.subtleBorder,
      ),
      backgroundColor: going ? context.semantic.positiveSurface : null,
      label: Text(
        member.status.label,
        style: context.text.labelSmall?.copyWith(
          color: going
              ? context.semantic.positive
              : context.colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: trip.closed
          ? null
          : () => state.setTripMembers(trip.id, [
              member.copyWith(
                status: going ? TripMemberStatus.maybe : TripMemberStatus.going,
              ),
            ]),
    );
  }

  Future<void> _onMenu(BuildContext context, AppState state, String v) async {
    switch (v) {
      case 'advance':
        await showTripContributionSheet(
          context,
          trip,
          presetFriendId: member.friendId,
        );
      case 'remove':
        final removed = await state.removeTripMember(trip.id, member.friendId);
        if (!removed && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${state.tripMemberName(member.friendId)} has '
                '${context.money(trip.advancesFrom(member.friendId))} in the '
                'pool. Delete or move those advances first, or mark them as '
                'a maybe.',
              ),
            ),
          );
        }
    }
  }
}

class _ContributionRow extends StatelessWidget {
  const _ContributionRow({required this.trip, required this.contribution});

  final Trip trip;
  final TripContribution contribution;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = contribution;
    return Dismissible(
      key: ValueKey('c-${c.id}'),
      direction: trip.closed
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: _deleteBackground(context),
      confirmDismiss: (_) => showConfirmSheet(
        context,
        title: 'Delete this advance?',
        message: 'The pool total is recalculated without it.',
      ),
      onDismissed: (_) => state.deleteTripContribution(trip.id, c.id),
      child: ListTile(
        onTap: trip.closed
            ? null
            : () => showTripContributionSheet(context, trip, existing: c),
        leading: Icon(
          Icons.south_west_rounded,
          color: context.semantic.positive,
        ),
        title: Text(
          state.tripMemberName(c.friendId),
          style: context.text.bodyLarge,
        ),
        subtitle: Text(
          '${context.friendly(c.date)}${c.note.isEmpty ? '' : ' · ${c.note}'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        trailing: Text(
          '+${context.money(c.amount)}',
          style: context.text.titleSmall
              ?.copyWith(color: context.semantic.positive)
              .numeric,
        ),
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.trip, required this.expense});

  final Trip trip;
  final TripExpense expense;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final e = expense;
    return Dismissible(
      key: ValueKey('e-${e.id}'),
      direction: trip.closed
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: _deleteBackground(context),
      confirmDismiss: (_) => showConfirmSheet(
        context,
        title: 'Delete this spend?',
        message: 'The totals are recalculated without it.',
      ),
      onDismissed: (_) => state.deleteTripExpense(trip.id, e.id),
      child: ListTile(
        onTap: trip.closed
            ? null
            : () => showTripExpenseSheet(context, trip, existing: e),
        leading: Icon(
          e.fromPool ? Icons.savings_rounded : Icons.person_rounded,
          color: context.semantic.negative,
        ),
        title: Text(e.title, style: context.text.bodyLarge),
        subtitle: Text(
          '${e.fromPool ? 'From the pool' : 'Paid by ${state.tripMemberName(e.paidBy!)}'}'
          ' · ${context.friendly(e.date)}'
          '${e.note.isEmpty ? '' : ' · ${e.note}'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        trailing: Text(
          '−${context.money(e.amount)}',
          style: context.text.titleSmall
              ?.copyWith(color: context.semantic.negative)
              .numeric,
        ),
      ),
    );
  }
}

Widget _deleteBackground(BuildContext context) => Container(
  alignment: Alignment.centerRight,
  padding: const EdgeInsets.only(right: 20),
  color: context.semantic.negativeSurface,
  child: Icon(Icons.delete_outline_rounded, color: context.semantic.negative),
);
