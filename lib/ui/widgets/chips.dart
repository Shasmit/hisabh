import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';

/// Chips are for choosing, buttons are for doing. A chip is a soft-cornered
/// tile so it never reads as one of the pill-shaped actions next to it, and it
/// keeps its size when picked so the row does not reflow under your finger.

/// A run of chips. Each chip is 40 tall inside a 48 touch target, so the
/// targets themselves leave the gap between rows — until large text makes the
/// chip fill its target, and the gap has to be added back.
class ChipGroup extends StatelessWidget {
  const ChipGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final growth = MediaQuery.textScalerOf(context).scale(20) - 20;
    return Wrap(
      spacing: 8,
      runSpacing: growth.clamp(0, 8),
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

/// One of several, with an optional icon.
class PickChip extends StatelessWidget {
  const PickChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPicked,
    this.icon,
    this.iconColor,
  });

  /// A spending category, its icon in the colour it has on every chart.
  PickChip.category(
    ExpenseCategory category, {
    super.key,
    required this.selected,
    required this.onPicked,
  }) : label = category.label,
       icon = category.icon,
       iconColor = category.color;

  final String label;
  final bool selected;
  final VoidCallback onPicked;
  final IconData? icon;

  /// Only while unpicked; on the filled chip the icon matches the label.
  final Color? iconColor;

  Color _unpicked(BuildContext context) {
    final color = iconColor;
    if (color == null) return context.colors.onSurfaceVariant;
    // The deeper category colours sink into a dark chip unless lifted.
    return context.colors.brightness == Brightness.dark
        ? Color.lerp(color, context.colors.onSurface, 0.35)!
        : color;
  }

  @override
  Widget build(BuildContext context) => ChoiceChip(
    selected: selected,
    onSelected: (_) => onPicked(),
    showCheckmark: false,
    avatar: icon == null
        ? null
        : Icon(
            icon,
            size: 18,
            color: selected ? context.colors.onPrimary : _unpicked(context),
          ),
    label: Text(label),
  );
}

/// A person. Their initials turn into a tick when picked.
class PersonChip extends StatelessWidget {
  /// One of several people.
  const PersonChip.single({
    super.key,
    required this.name,
    required this.friend,
    required this.selected,
    required this.onPicked,
  }) : multiple = false;

  /// Any number of people.
  PersonChip.multiple({
    super.key,
    required Friend this.friend,
    required this.selected,
    required this.onPicked,
  }) : name = friend.name,
       multiple = true;

  final String name;

  /// Null for the user themselves, or someone since removed.
  final Friend? friend;
  final bool selected;
  final VoidCallback onPicked;
  final bool multiple;

  @override
  Widget build(BuildContext context) {
    final mark = _PersonMark(friend: friend, selected: selected);
    return multiple
        ? FilterChip(
            selected: selected,
            onSelected: (_) => onPicked(),
            showCheckmark: false,
            avatar: mark,
            label: Text(name),
          )
        : ChoiceChip(
            selected: selected,
            onSelected: (_) => onPicked(),
            showCheckmark: false,
            avatar: mark,
            label: Text(name),
          );
  }
}

class _PersonMark extends StatelessWidget {
  const _PersonMark({required this.friend, required this.selected});

  final Friend? friend;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = selected ? colors.primary : colors.onSurface;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? colors.onPrimary : context.semantic.subtleBorder,
      ),
      child: selected
          ? Icon(Icons.check_rounded, size: 16, color: ink)
          : friend == null
          ? Icon(Icons.person_rounded, size: 15, color: ink)
          : Text(
              friend!.initials,
              textScaler: TextScaler.noScaling,
              style: context.text.labelLarge?.copyWith(
                fontSize: 10.5,
                height: 1,
                color: ink,
              ),
            ),
    );
  }
}

/// Adds something to the row rather than picking from it, so it has no fill.
class AddChip extends StatelessWidget {
  const AddChip({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ActionChip(
    onPressed: onPressed,
    color: const WidgetStatePropertyAll(Colors.transparent),
    side: BorderSide(color: context.statement.strongLine),
    avatar: Icon(Icons.add_rounded, size: 18, color: context.colors.onSurface),
    label: Text(label),
  );
}
