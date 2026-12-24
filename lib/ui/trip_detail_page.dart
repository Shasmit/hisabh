import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'trip_editor.dart';
import 'trip_sheets.dart';
import 'widgets/common.dart';
import 'widgets/confirm_sheet.dart';
import 'widgets/sheets.dart';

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
      return const StatementPage(title: 'Trip not found', children: []);
    }

    return StatementPage(
      title: trip.name,
      eyebrow: _when(context, trip),
      barActions: [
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
      action: trip.closed
          ? null
          : PageAction(label: 'Add', onPressed: () => _addMenu(context, trip)),
      header: (context) => _PoolSummary(trip: trip),
      children: [
        StatementSection(
          title: 'People',
          subtitle: trip.members.isEmpty
              ? 'Nobody on it yet'
              : '${pluralize(trip.going.length, 'person', 'people')} in'
                    '${trip.maybes.isEmpty ? '' : ' · ${trip.maybes.length} maybe'}',
          action: trip.closed
              ? null
              : TextButton.icon(
                  onPressed: () => showTripMembersSheet(context, trip),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Add people'),
                ),
          child: trip.members.isEmpty
              ? _hint(
                  context,
                  'Add the people who are in, or might be. Advances and shares '
                  'hang off them.',
                )
              : Column(
                  children: [
                    const LedgerHeading(left: 'Person', right: 'Balance'),
                    for (final m in trip.members)
                      _MemberRow(trip: trip, member: m),
                  ],
                ),
        ),
        SectionPair(
          first: StatementSection(
            title: 'Advances',
            subtitle: trip.contributions.isEmpty
                ? 'Nothing paid in yet'
                : '${context.money(trip.raised)} raised',
            action: trip.closed || trip.members.isEmpty
                ? null
                : TextButton.icon(
                    onPressed: () => showTripContributionSheet(context, trip),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Record'),
                  ),
            child: trip.contributions.isEmpty
                ? _hint(context, 'Each advance someone hands over goes here.')
                : Column(
                    children: [
                      const LedgerHeading(left: 'From', right: 'Amount'),
                      for (final c in trip.contributions)
                        _ContributionRow(trip: trip, contribution: c),
                    ],
                  ),
          ),
          second: StatementSection(
            title: 'Spending',
            subtitle: trip.expenses.isEmpty
                ? 'Nothing spent yet'
                : '${context.money(trip.spent)} across '
                      '${pluralize(trip.expenses.length, 'thing')}',
            action: trip.closed
                ? null
                : TextButton.icon(
                    onPressed: () => showTripExpenseSheet(context, trip),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Record'),
                  ),
            child: trip.expenses.isEmpty
                ? _hint(
                    context,
                    'Jeep, hotel, food — whatever the trip paid for.',
                  )
                : Column(
                    children: [
                      const LedgerHeading(left: 'Description', right: 'Amount'),
                      for (final e in trip.expenses)
                        _ExpenseRow(trip: trip, expense: e),
                    ],
                  ),
          ),
        ),
        if (trip.note.isNotEmpty)
          StatementSection(
            title: 'Notes',
            divider: false,
            child: Text(trip.note, style: context.text.bodyMedium),
          ),
      ],
    );
  }

  String _when(BuildContext context, Trip trip) {
    final start = trip.startDate;
    if (start == null) return 'No dates set';
    final end = trip.endDate;
    if (end == null) return context.fullDate(start);
    return '${context.fullDate(start)} – ${context.fullDate(end)}';
  }

  Widget _hint(BuildContext context, String text) => Text(
    text,
    style: context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    ),
  );

  Future<void> _addMenu(BuildContext context, Trip trip) async {
    final choice = await showOptionsSheet<String>(
      context,
      title: 'Add to the trip',
      options: [
        SheetOption(
          value: 'in',
          icon: Icons.savings_outlined,
          title: 'Advance paid in',
          subtitle: 'Someone put money into the pool',
          enabled: trip.members.isNotEmpty,
        ),
        const SheetOption(
          value: 'out',
          icon: Icons.receipt_long_outlined,
          title: 'Spent on the trip',
          subtitle: 'Something the trip paid for',
        ),
        const SheetOption(
          value: 'people',
          icon: Icons.person_add_alt_outlined,
          title: 'People',
          subtitle: 'Who is in, who is a maybe',
        ),
      ],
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
      preview: ConfirmPreview(
        title: trip.name,
        detail: 'raised so far',
        amount: context.money(trip.raised),
      ),
    );
    if (!ok || !context.mounted) return;
    await state.deleteTrip(trip.id);
    if (context.mounted) Navigator.pop(context);
  }
}

/// The pool at a glance: what came in, what went out, what is left — and
/// what each person's slice comes to.
class _PoolSummary extends StatelessWidget {
  const _PoolSummary({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final s = context.semantic;
    final overdrawn = trip.inHand < -0.004;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: Text('In hand', style: context.statement.caption)),
            if (trip.closed)
              StatusTag('Done', color: context.colors.onSurfaceVariant),
          ],
        ),
        MoneyFigure(
          '${overdrawn ? '−' : ''}${context.money(trip.inHand.abs())}',
          size: 60,
          color: overdrawn ? s.negative : null,
        ),
        if (overdrawn)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'The pool has spent more than it holds.',
              style: context.text.bodySmall?.copyWith(color: s.negative),
            ),
          ),
        const SizedBox(height: 18),
        FigureColumns(
          perRow: 2,
          children: [
            StatTile(label: 'Raised', value: context.money(trip.raised)),
            StatTile(label: 'Spent', value: context.money(trip.spent)),
            StatTile(
              label: 'Per head',
              value: trip.going.isEmpty ? '—' : context.money(trip.perHead),
              caption: trip.going.isEmpty
                  ? 'nobody in yet'
                  : 'across ${pluralize(trip.going.length, 'person', 'people')} in',
            ),
            trip.targetPerHead == null
                ? const StatTile(
                    label: 'Advance each',
                    value: '—',
                    caption: 'no target set',
                  )
                : StatTile(
                    label: 'Still to collect',
                    value: context.money(trip.stillToCollect),
                    color: trip.stillToCollect > 0.004 ? s.warning : null,
                    caption: '${context.money(trip.targetPerHead!)} each',
                  ),
          ],
        ),
      ],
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
        ? FriendAvatar(friend: friend)
        : const FriendAvatar.self();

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

    // A LedgerRow with one more line: the status under the name is tappable,
    // so it needs room of its own.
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
    final sign = balance < -0.004
        ? '−'
        : balance > 0.004
        ? '+'
        : '';
    final signed = '$sign${context.money(balance.abs())}';
    final nameText = Text(
      name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: context.text.titleSmall,
    );
    final putInText = Text(
      putInLine,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: context.text.labelSmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: s.subtleBorder)),
      ),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isTight(context, taken: 96)) ...[
                  nameText,
                  const SizedBox(height: 3),
                  putInText,
                  if (showBalance)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: AmountColumn(
                        amount: signed,
                        color: balanceColor,
                        note: balanceLabel,
                        noteColor: balanceColor,
                        alignStart: true,
                      ),
                    ),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            nameText,
                            const SizedBox(height: 3),
                            putInText,
                          ],
                        ),
                      ),
                      if (showBalance) ...[
                        const SizedBox(width: 10),
                        AmountColumn(
                          amount: signed,
                          color: balanceColor,
                          note: balanceLabel,
                          noteColor: balanceColor,
                        ),
                      ],
                    ],
                  ),
                Wrap(
                  spacing: 14,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusToggle(context, state),
                    if (paidUp) StatusTag('Paid up', color: s.positive),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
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

  /// In or a maybe; tapping it says the other.
  Widget _statusToggle(BuildContext context, AppState state) {
    final going = member.isGoing;
    return Semantics(
      button: !trip.closed,
      hint: trip.closed
          ? null
          : going
          ? 'Mark as a maybe'
          : 'Mark as in',
      child: InkWell(
        onTap: trip.closed
            ? null
            : () => state.setTripMembers(trip.id, [
                member.copyWith(
                  status: going
                      ? TripMemberStatus.maybe
                      : TripMemberStatus.going,
                ),
              ]),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusTag(
                member.status.label,
                color: going
                    ? context.semantic.positive
                    : context.colors.onSurfaceVariant,
              ),
              if (!trip.closed) ...[
                const SizedBox(width: 3),
                Icon(
                  Icons.swap_horiz_rounded,
                  size: 15,
                  color: context.colors.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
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
      background: const DeleteBackground(),
      confirmDismiss: (_) => showConfirmSheet(
        context,
        title: 'Delete this advance?',
        message: 'The pool total is recalculated without it.',
      ),
      onDismissed: (_) => state.deleteTripContribution(trip.id, c.id),
      child: LedgerRow(
        onTap: trip.closed
            ? null
            : () => showTripContributionSheet(context, trip, existing: c),
        title: state.tripMemberName(c.friendId),
        meta:
            '${context.friendly(c.date)}${c.note.isEmpty ? '' : ' · ${c.note}'}',
        amount: '+${context.money(c.amount)}',
        amountColor: context.semantic.positive,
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
      background: const DeleteBackground(),
      confirmDismiss: (_) => showConfirmSheet(
        context,
        title: 'Delete this spend?',
        message: 'The totals are recalculated without it.',
      ),
      onDismissed: (_) => state.deleteTripExpense(trip.id, e.id),
      child: LedgerRow(
        onTap: trip.closed
            ? null
            : () => showTripExpenseSheet(context, trip, existing: e),
        title: e.title,
        titleLines: 2,
        meta:
            '${context.friendly(e.date)} · '
            '${e.fromPool ? 'from the pool' : 'paid by ${state.tripMemberName(e.paidBy!)}'}'
            '${e.note.isEmpty ? '' : ' · ${e.note}'}',
        amount: '−${context.money(e.amount)}',
      ),
    );
  }
}
