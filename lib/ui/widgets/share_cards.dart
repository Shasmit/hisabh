import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../export/ledger_summary.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import 'app_logo.dart';
import 'common.dart';

/// Width every exported image is laid out at, so output does not change shape
/// with the device it was made on.
const kShareCardWidth = 720.0;

/// Beyond this the PNG gets unwieldy and the rows unreadable when scaled down,
/// so the card says how many it left off rather than running forever.
const kShareCardMaxRows = 40;

/// The most an attached picture is allowed to take up on the card. A payment
/// QR wants to be big enough to scan off a phone screen; a photo wants not to
/// bury the numbers it was attached to.
const kShareAttachmentMaxHeight = 300.0;

/// What the user adds on top of the numbers when they share: a line in their
/// own words, and a picture — most often a payment QR for whoever receives it.
///
/// Kept as one value rather than two loose parameters so the preview screen
/// can hand the whole of it to any card and rebuild on every keystroke.
class ShareExtras {
  const ShareExtras({this.note = '', this.image});

  final String note;

  /// PNG/JPEG bytes as they came off the picker. Held in memory rather than
  /// copied somewhere: the card is captured while this screen is open, and a
  /// picture the user only wanted on one image should not outlive it.
  final Uint8List? image;

  String get trimmedNote => note.trim();

  bool get hasNote => trimmedNote.isNotEmpty;
  bool get hasImage => image != null;
  bool get isEmpty => !hasNote && !hasImage;

  ShareExtras copyWith({
    String? note,
    Uint8List? image,
    bool clearImage = false,
  }) => ShareExtras(
    note: note ?? this.note,
    image: clearImage ? null : (image ?? this.image),
  );
}

/// Shared frame: dark header with the totals, the caller's body, whatever the
/// user added, a dated footer.
class _ShareFrame extends StatelessWidget {
  const _ShareFrame({
    required this.title,
    required this.subtitle,
    required this.figures,
    required this.child,
    this.extras = const ShareExtras(),
  });

  final String title;
  final String subtitle;

  /// The totals, built inside the header's dark theme.
  final WidgetBuilder figures;
  final Widget child;

  /// Rendered between the data and the footer, so a payment QR reads as part
  /// of the same sheet rather than something stapled underneath it.
  final ShareExtras extras;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: kShareCardWidth,
      color: context.colors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: AppPalette.ink,
            child: Theme(
              data: AppTheme.masthead,
              child: Builder(
                builder: (context) => Padding(
                  padding: const EdgeInsets.fromLTRB(32, 28, 32, 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: context.text.displaySmall,
                            ),
                          ),
                          const SizedBox(width: 24),
                          const AppLogo(height: 24),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(subtitle, style: context.statement.caption),
                      const SizedBox(height: 22),
                      figures(context),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 26, 32, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                child,
                if (!extras.isEmpty) ...[
                  const SizedBox(height: 24),
                  _ShareExtrasBlock(extras: extras),
                ],
                const SizedBox(height: 22),
                Text(
                  'Exported ${context.fullDate(DateTime.now())}',
                  style: context.text.labelSmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The user's own note and picture, under a rule of their own.
///
/// Deliberately understated: it sits under the numbers rather than competing
/// with them, and the picture is bounded so a full-resolution photo cannot
/// push the actual khata off the top of the image.
class _ShareExtrasBlock extends StatelessWidget {
  const _ShareExtrasBlock({required this.extras});

  final ShareExtras extras;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 20),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.statement.strongLine)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (extras.hasNote)
            Text(extras.trimmedNote, style: context.text.bodyLarge),
          if (extras.hasNote && extras.hasImage) const SizedBox(height: 14),
          if (extras.hasImage)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: kShareAttachmentMaxHeight,
                ),
                child: Image.memory(
                  extras.image!,
                  fit: BoxFit.contain,
                  // The card is captured straight off the screen, so a
                  // picture that is still decoding would be captured as a
                  // gap. Painting it synchronously from bytes already in
                  // memory is what keeps it in the PNG.
                  gaplessPlayback: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The whole money-between-friends list as one shareable image.
class LedgerShareCard extends StatelessWidget {
  const LedgerShareCard({
    super.key,
    required this.summary,
    this.extras = const ShareExtras(),
    this.subtitleOverride,
  });

  final LedgerSummary summary;
  final ShareExtras extras;

  /// Set when the card covers a hand-picked few rather than everyone, so the
  /// image does not claim to be the whole khata when it is not.
  final String? subtitleOverride;

  @override
  Widget build(BuildContext context) {
    final rows = summary.rows.take(kShareCardMaxRows).toList();
    final hidden = summary.rows.length - rows.length;

    return _ShareFrame(
      title: 'Money between friends',
      extras: extras,
      subtitle:
          subtitleOverride ??
          '${pluralize(summary.rows.length, 'person', 'people')} '
              'on the khata',
      figures: (context) => FigureColumns(
        children: [
          StatTile(
            label: 'Coming back',
            value: context.money(summary.totalReceivable),
            color: context.semantic.positive,
          ),
          StatTile(
            label: 'To return',
            value: context.money(summary.totalPayable),
            color: context.semantic.negative,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LedgerHeading(left: 'Friend', right: 'Balance'),
          for (final row in rows) _PersonRow(row: row),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '+ ${pluralize(hidden, 'more person', 'more people')} not '
                'shown — the spreadsheet export has everyone.',
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.row});

  final LedgerSummaryRow row;

  @override
  Widget build(BuildContext context) => LedgerRow(
    leading: FriendAvatar(friend: row.friend),
    title: row.friend.name,
    meta:
        'Covered ${context.money(row.lent)} · back '
        '${context.money(row.received)}',
    amount: context.money(row.net.abs()),
    amountColor: row.balance.color(context),
    amountNote: row.status,
    amountNoteColor: row.balance.color(context),
  );
}

/// One person's ledger as a shareable image — the thing you send to the
/// person you are settling up with.
class FriendShareCard extends StatelessWidget {
  const FriendShareCard({
    super.key,
    required this.row,
    this.extras = const ShareExtras(),
  });

  final LedgerSummaryRow row;
  final ShareExtras extras;

  @override
  Widget build(BuildContext context) {
    final balance = row.balance;
    final entries = [...balance.entries]
      ..sort((a, b) => b.date.compareTo(a.date));
    final shown = entries.take(kShareCardMaxRows).toList();
    final hidden = entries.length - shown.length;

    return _ShareFrame(
      title: row.friend.name,
      extras: extras,
      subtitle: balance.isSettled
          ? 'Settled up'
          : balance.owesMe
          ? 'Coming back to you'
          : 'For you to return',
      figures: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MoneyFigure(
            context.money(balance.net.abs()),
            size: 72,
            color: balance.isSettled ? null : balance.color(context),
          ),
          const SizedBox(height: 22),
          FigureColumns(
            children: [
              StatTile(label: 'You covered', value: context.money(row.lent)),
              StatTile(label: 'Got back', value: context.money(row.received)),
            ],
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Every entry', style: context.text.titleLarge),
          const SizedBox(height: 14),
          const LedgerHeading(left: 'Entry', right: 'Amount'),
          for (final e in shown) _EntryRow(entry: e),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '+ ${pluralize(hidden, 'older entry', 'older entries')} not '
                'shown.',
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final increasesDebt = entry.delta > 0;
    final color = increasesDebt
        ? context.semantic.positive
        : context.semantic.negative;
    return LedgerRow(
      title: entry.kind.label,
      meta: [
        context.fullDate(entry.date),
        if (entry.note.isNotEmpty) entry.note,
      ].join(' · '),
      amount: '${increasesDebt ? '+' : '−'}${context.money(entry.amount)}',
      amountColor: color,
    );
  }
}
