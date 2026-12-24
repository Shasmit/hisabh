import 'package:flutter/material.dart';

import '../../data/app_state.dart';

/// Toggles whether salary figures are shown or masked.
///
/// The choice is stored in settings rather than held per screen, so hiding it
/// on the dashboard also hides it on the salary history and stays hidden after
/// a restart — a privacy switch is not much use if it resets itself.
class SalaryVisibilityButton extends StatelessWidget {
  const SalaryVisibilityButton({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final hidden = state.settings.salaryHidden;
    return _VisibilityButton(
      hidden: hidden,
      tooltip: hidden ? 'Show salary' : 'Hide salary',
      onToggle: () =>
          state.updateSettings(state.settings.copyWith(salaryHidden: !hidden)),
    );
  }
}

/// Toggles whether spending figures are shown or masked. Stored in settings
/// for the same reason salary visibility is: the expenses list and the
/// dashboard show the same numbers, so the switch has to cover both.
class ExpenseVisibilityButton extends StatelessWidget {
  const ExpenseVisibilityButton({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final hidden = state.settings.expensesHidden;
    return _VisibilityButton(
      hidden: hidden,
      tooltip: hidden ? 'Show amounts' : 'Hide amounts',
      onToggle: () => state.updateSettings(
        state.settings.copyWith(expensesHidden: !hidden),
      ),
    );
  }
}

class _VisibilityButton extends StatelessWidget {
  const _VisibilityButton({
    required this.hidden,
    required this.tooltip,
    required this.onToggle,
  });

  final bool hidden;
  final String tooltip;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onToggle,
      icon: Icon(
        hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
        size: 20,
      ),
    );
  }
}
