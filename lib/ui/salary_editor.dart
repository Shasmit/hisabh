import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';
import 'widgets/sheets.dart';
import 'widgets/statement.dart';

/// Records the pay for one month. Pass [month] to edit a specific month,
/// otherwise it opens on the current one.
Future<bool?> showSalaryEditor(BuildContext context, {DateTime? month}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => SalaryEditorSheet(month: month),
  );
}

class SalaryEditorSheet extends StatefulWidget {
  const SalaryEditorSheet({super.key, this.month});

  final DateTime? month;

  @override
  State<SalaryEditorSheet> createState() => _SalaryEditorSheetState();
}

class _SalaryEditorSheetState extends State<SalaryEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late DateTime _forMonth = widget.month ?? DateTime.now();
  DateTime _receivedOn = DateTime.now();
  bool _saving = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    // Editing a month that already has pay should start from what is there.
    final existing = AppScope.of(context).salaryForMonth(_forMonth);
    if (existing != null) {
      _amount.text = formatAmount(existing.amount);
      _note.text = existing.note;
      _receivedOn = existing.receivedOn;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _amountValue =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    await AppScope.of(context).setSalary(
      forMonth: _forMonth,
      receivedOn: _receivedOn,
      amount: _amountValue,
      note: _note.text,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final symbol = state.settings.currencySymbol;
    final expected = state.expectedPayDate(_forMonth);
    final daysLate = DateTime(
      _receivedOn.year,
      _receivedOn.month,
      _receivedOn.day,
    ).difference(expected).inDays;

    return FormSheet(
      formKey: _formKey,
      title: 'Salary',
      description: 'One entry per month. Recording a month again replaces it.',
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save salary'),
        ),
      ),
      children: [
        AmountField(
          controller: _amount,
          symbol: symbol,
          autofocus: true,
          validator: (_) => _amountValue <= 0 ? 'Enter an amount' : null,
        ),
        const SizedBox(height: 14),
        _monthRow(context),
        const Divider(),
        _receivedRow(context),
        const Divider(),
        const SizedBox(height: 14),
        _timingNote(context, expected, daysLate),
        const SizedBox(height: 20),
        TextFormField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
        ),
      ],
    );
  }

  Widget _monthRow(BuildContext context) => _row(
    'Salary for',
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: () => setState(
            () => _forMonth = context.calendar.monthStep(_forMonth, -1),
          ),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Flexible(
          child: Text(
            context.monthLabel(_forMonth),
            textAlign: TextAlign.center,
            style: context.statement.caption.copyWith(
              fontSize: 19,
              color: context.colors.onSurface,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: () => setState(
            () => _forMonth = context.calendar.monthStep(_forMonth, 1),
          ),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    ),
  );

  /// A label and its control. The control drops underneath when the two do not
  /// fit side by side, which large text settings make likely.
  Widget _row(String label, Widget control) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label, style: context.text.labelLarge),
        control,
      ],
    ),
  );

  Widget _receivedRow(BuildContext context) {
    return _row(
      'Received on',
      OutlinedButton.icon(
        onPressed: () async {
          final picked = await pickAppDate(
            context: context,
            initial: _receivedOn,
            first: DateTime(2015),
            last: DateTime.now().add(const Duration(days: 365)),
          );
          if (picked != null) setState(() => _receivedOn = picked);
        },
        icon: const Icon(Icons.calendar_today_outlined, size: 16),
        label: Text(context.fullDate(_receivedOn)),
      ),
    );
  }

  /// Live feedback, so the lateness is visible while entering rather than only
  /// after saving.
  Widget _timingNote(BuildContext context, DateTime expected, int daysLate) {
    final semantic = context.semantic;
    final color = switch (daysLate) {
      > 0 => semantic.negative,
      < 0 => semantic.positive,
      _ => semantic.info,
    };
    final timing = SalaryTiming(
      entry: SalaryEntry(
        id: '',
        forMonth: _forMonth,
        receivedOn: _receivedOn,
        amount: 0,
      ),
      expectedOn: expected,
      daysLate: daysLate,
    );
    return NoteLine(
      '${timing.label} — due ${context.fullDate(expected)}',
      icon: Icons.schedule_rounded,
      color: color,
    );
  }
}
