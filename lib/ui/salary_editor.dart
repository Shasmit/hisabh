import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';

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

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Salary', style: context.text.titleLarge),
              const SizedBox(height: 4),
              Text(
                'One entry per month. Recording a month again replaces it.',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: '$symbol ',
                ),
                validator: (_) => _amountValue <= 0 ? 'Enter an amount' : null,
              ),
              const SizedBox(height: 14),
              _monthRow(context),
              const SizedBox(height: 10),
              _receivedRow(context),
              const SizedBox(height: 12),
              _timingNote(context, expected, daysLate),
              const SizedBox(height: 14),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Save salary'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monthRow(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text('Salary for', style: context.text.bodyMedium)),
        IconButton(
          onPressed: () => setState(
            () => _forMonth = context.calendar.monthStep(_forMonth, -1),
          ),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Text(context.monthLabel(_forMonth), style: context.text.titleSmall),
        IconButton(
          onPressed: () => setState(
            () => _forMonth = context.calendar.monthStep(_forMonth, 1),
          ),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }

  Widget _receivedRow(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text('Received on', style: context.text.bodyMedium)),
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
          icon: const Icon(Icons.calendar_today_rounded, size: 16),
          label: Text(context.fullDate(_receivedOn)),
        ),
      ],
    );
  }

  /// Live feedback, so the lateness is visible while entering rather than only
  /// after saving.
  Widget _timingNote(BuildContext context, DateTime expected, int daysLate) {
    final semantic = context.semantic;
    final (color, surface) = switch (daysLate) {
      > 0 => (semantic.negative, semantic.negativeSurface),
      < 0 => (semantic.positive, semantic.positiveSurface),
      _ => (semantic.info, semantic.infoSurface),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        '${timing.label} — due ${context.fullDate(expected)}',
        style: context.text.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
