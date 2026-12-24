import 'package:flutter/material.dart';

import '../../insights/insight_engine.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import 'statement.dart';

export 'statement.dart';

/// A self-contained entry in a longer list, closed off by a rule rather than
/// boxed in.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 18),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.semantic.subtleBorder),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A category's colour, small. Always next to the category's name.
class CategoryDot extends StatelessWidget {
  const CategoryDot({super.key, required this.category, this.size = 7});

  final ExpenseCategory category;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: category.color, shape: BoxShape.circle),
  );
}

/// Initials in an outlined circle.
class FriendAvatar extends StatelessWidget {
  const FriendAvatar({super.key, required Friend this.friend, this.size = 36});

  /// The user themselves, who is on trips but not on their own friends list.
  const FriendAvatar.self({super.key, this.size = 36}) : friend = null;

  final Friend? friend;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: context.statement.strongLine),
      ),
      child: friend == null
          ? Icon(
              Icons.person_outline_rounded,
              size: size * 0.5,
              color: context.colors.onSurface,
            )
          : Text(
              friend!.initials,
              textScaler: TextScaler.noScaling,
              style: context.text.labelLarge?.copyWith(
                fontSize: size * 0.34,
                height: 1,
              ),
            ),
    );
  }
}

/// Renders one [Insight] as an entry. Tone drives the tag, never the layout.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, required this.insight});

  final Insight insight;

  ({Color color, String word}) _tone(BuildContext context) {
    final s = context.semantic;
    return switch (insight.tone) {
      InsightTone.good => (color: s.positive, word: 'Good'),
      InsightTone.watch => (color: s.warning, word: 'Watch'),
      InsightTone.alert => (color: s.negative, word: 'Act'),
      InsightTone.neutral => (color: s.info, word: 'Note'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tone = _tone(context);
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusTag(tone.word, color: tone.color),
                ),
              ),
              if (insight.metric != null)
                AmountColumn(amount: insight.metric!, color: tone.color),
            ],
          ),
          const SizedBox(height: 7),
          Text(insight.title, style: context.text.titleMedium),
          const SizedBox(height: 5),
          Text(
            insight.body,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// How a balance with a friend reads: its colour, and the words that go with
/// it wherever it is shown.
extension BalanceWording on FriendBalance {
  Color color(BuildContext context) => isSettled
      ? context.colors.onSurfaceVariant
      : owesMe
      ? context.semantic.positive
      : context.semantic.negative;

  String get word => isSettled
      ? 'settled'
      : owesMe
      ? 'coming back'
      : 'to return';
}

/// What a confirmation is about to act on: a name, a detail, an amount.
class ConfirmPreview extends StatelessWidget {
  const ConfirmPreview({
    super.key,
    required this.title,
    this.detail,
    this.amount,
  });

  final String title;
  final String? detail;
  final String? amount;

  @override
  Widget build(BuildContext context) =>
      LedgerRow(title: title, meta: detail, amount: amount, divider: false);
}

/// Compact enough for a chart axis: "2.5k", "1.2L".
String axisAmount(double value) {
  String trim(double v) =>
      v.toStringAsFixed(v % 1 == 0 ? 0 : 1).replaceAll('.0', '');
  if (value >= 100000) return '${trim(value / 100000)}L';
  if (value >= 1000) return '${trim(value / 1000)}k';
  return formatAmount(value);
}
