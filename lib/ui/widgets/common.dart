import 'package:flutter/material.dart';

import '../../insights/insight_engine.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';

/// Padded, bordered container used for nearly every block in the app.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleMedium),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.size = 44});

  final ExpenseCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: category.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(category.icon, size: size * 0.5, color: category.color),
    );
  }
}

class FriendAvatar extends StatelessWidget {
  const FriendAvatar({super.key, required this.friend, this.size = 44});

  final Friend friend;
  final double size;

  /// Stable per-friend colour derived from the id, so avatars stay recognisable.
  Color _color() {
    const palette = [
      Color(0xFF4C7DF0),
      Color(0xFF3FA796),
      Color(0xFFE0568A),
      Color(0xFFF2A03D),
      Color(0xFF8B6FE8),
      Color(0xFF16A0A0),
      Color(0xFFEF6C4D),
    ];
    return palette[friend.id.hashCode.abs() % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Text(
        friend.initials,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(26),
              ),
              child: Icon(icon, size: 34, color: context.colors.primary),
            ),
            const SizedBox(height: 18),
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Small labelled figure — used in rows of two or three.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.color,
    this.icon,
  });

  final String label;
  final String value;
  final String? caption;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.colors.onSurface;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: tint),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              // The value slot is always a figure, so it takes the numeric face.
              style: context.text.titleLarge?.copyWith(color: tint).numeric,
            ),
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                caption!,
                maxLines: 2,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Renders one [Insight] as a card. Tone drives the colour, never the layout.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, required this.insight, this.compact = false});

  final Insight insight;
  final bool compact;

  ({Color fg, Color bg, String word}) _tone(BuildContext context) {
    final s = context.semantic;
    return switch (insight.tone) {
      InsightTone.good => (fg: s.positive, bg: s.positiveSurface, word: 'Good'),
      InsightTone.watch => (fg: s.warning, bg: s.warningSurface, word: 'Watch'),
      InsightTone.alert => (fg: s.negative, bg: s.negativeSurface, word: 'Act'),
      InsightTone.neutral => (fg: s.info, bg: s.infoSurface, word: 'Note'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tone = _tone(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tone.bg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(insight.icon, size: 20, color: tone.fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      insight.title,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tone.bg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        tone.word.toUpperCase(),
                        style: context.text.labelSmall?.copyWith(
                          color: tone.fg,
                          fontWeight: FontWeight.w700,
                          fontSize: 9.5,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (insight.metric != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    insight.metric!,
                    style: context.text.titleSmall?.copyWith(color: tone.fg),
                  ),
                ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 12),
            Text(
              insight.body,
              style: context.text.bodyMedium?.copyWith(
                height: 1.5,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Coloured pill for balances: green when money is coming to you.
class BalancePill extends StatelessWidget {
  const BalancePill({
    super.key,
    required this.text,
    required this.positive,
    this.neutral = false,
  });

  final String text;
  final bool positive;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final s = context.semantic;
    final fg = neutral
        ? context.colors.onSurfaceVariant
        : positive
        ? s.positive
        : s.negative;
    final bg = neutral
        ? s.subtleBorder.withValues(alpha: 0.5)
        : positive
        ? s.positiveSurface
        : s.negativeSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: context.text.labelLarge?.copyWith(color: fg).numeric,
      ),
    );
  }
}
