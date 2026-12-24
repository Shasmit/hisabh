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

/// Shared frame: brand header, the caller's body, whatever the user added,
/// a dated footer.
class _ShareFrame extends StatelessWidget {
  const _ShareFrame({
    required this.title,
    required this.subtitle,
    required this.child,
    this.extras = const ShareExtras(),
  });

  final String title;
  final String subtitle;
  final Widget child;

  /// Rendered between the data and the footer, so a payment QR reads as part
  /// of the same sheet rather than something stapled underneath it.
  final ShareExtras extras;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: kShareCardWidth,
      color: context.colors.surface,
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.headlineSmall),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const AppLogo(height: 22),
            ],
          ),
          const SizedBox(height: 18),
          child,
          if (!extras.isEmpty) ...[
            const SizedBox(height: 18),
            _ShareExtrasBlock(extras: extras),
          ],
          const SizedBox(height: 18),
          Divider(color: context.semantic.subtleBorder, height: 1),
          const SizedBox(height: 10),
          Text(
            'Exported ${context.fullDate(DateTime.now())}',
            style: context.text.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// The user's own note and picture, drawn as one tinted panel.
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (extras.hasNote)
            Text(extras.trimmedNote, style: context.text.bodyMedium),
          if (extras.hasNote && extras.hasImage) const SizedBox(height: 14),
          if (extras.hasImage)
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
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
    final s = context.semantic;

    return _ShareFrame(
      title: 'Money between friends',
      extras: extras,
      subtitle:
          subtitleOverride ??
          '${pluralize(summary.rows.length, 'person', 'people')} '
              'on the khata',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: 'Coming back',
                  value: context.money(summary.totalReceivable),
                  color: s.positive,
                  icon: Icons.south_west_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StatTile(
                  label: 'To return',
                  value: context.money(summary.totalPayable),
                  color: s.negative,
                  icon: Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final row in rows) ...[
            _PersonRow(row: row),
            if (row != rows.last) Divider(color: s.subtleBorder, height: 1),
          ],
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
  Widget build(BuildContext context) {
    final s = context.semantic;
    final color = row.balance.owesMe
        ? s.positive
        : row.balance.iOwe
        ? s.negative
        : context.colors.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          FriendAvatar(friend: row.friend, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.friend.name, style: context.text.titleSmall),
                const SizedBox(height: 1),
                Text(
                  'Covered ${context.money(row.lent)} · back '
                  '${context.money(row.received)}',
                  style: context.text.labelSmall
                      ?.copyWith(color: context.colors.onSurfaceVariant)
                      .numeric,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                context.money(row.net.abs()),
                style: context.text.titleMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.w700)
                    .numeric,
              ),
              Text(
                row.status,
                style: context.text.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
    final s = context.semantic;
    final balance = row.balance;
    final color = balance.owesMe
        ? s.positive
        : balance.iOwe
        ? s.negative
        : context.colors.onSurfaceVariant;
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Text(
                  context.money(balance.net.abs()),
                  style: context.text.displaySmall
                      ?.copyWith(color: color)
                      .numeric,
                ),
                const SizedBox(height: 2),
                Text(
                  balance.isSettled
                      ? 'Nothing outstanding'
                      : balance.owesMe
                      ? 'coming back from ${row.friend.name}'
                      : 'for you to return to ${row.friend.name}',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: 'You covered',
                  value: context.money(row.lent),
                  icon: Icons.north_east_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StatTile(
                  label: 'Got back',
                  value: context.money(row.received),
                  icon: Icons.south_west_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Every entry', style: context.text.titleSmall),
          const SizedBox(height: 4),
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.kind.label, style: context.text.bodyMedium),
                if (entry.note.isNotEmpty)
                  Text(
                    entry.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            context.fullDate(entry.date),
            style: context.text.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 110,
            child: Text(
              '${increasesDebt ? '+' : '−'}${context.money(entry.amount)}',
              textAlign: TextAlign.right,
              style: context.text.titleSmall?.copyWith(color: color).numeric,
            ),
          ),
        ],
      ),
    );
  }
}
