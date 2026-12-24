import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'widgets/calendar_picker.dart';

/// Names a trip, or renames one. Pass [trip] to edit; leave it null to create.
///
/// People, advances and spending are not here — they are added on the trip
/// itself, where the running totals are in view. This is only the shell.
///
/// Returns the saved trip, or null if the user backed out.
Future<Trip?> showTripEditor(BuildContext context, {Trip? trip}) {
  return showModalBottomSheet<Trip>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TripEditorSheet(trip: trip),
  );
}

class _TripEditorSheet extends StatefulWidget {
  const _TripEditorSheet({this.trip});

  final Trip? trip;

  @override
  State<_TripEditorSheet> createState() => _TripEditorSheetState();
}

class _TripEditorSheetState extends State<_TripEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.trip?.name ?? '');
  late final _note = TextEditingController(text: widget.trip?.note ?? '');
  late final _target = TextEditingController(
    text: widget.trip?.targetPerHead == null
        ? ''
        : formatAmount(
            widget.trip!.targetPerHead!,
            decimals: widget.trip!.targetPerHead! % 1 != 0,
          ),
  );
  late DateTime? _start = widget.trip?.startDate;
  late DateTime? _end = widget.trip?.endDate;
  bool _saving = false;

  bool get _isEditing => widget.trip != null;

  double? get _targetValue {
    final raw = _target.text.replaceAll(',', '').trim();
    if (raw.isEmpty) return null;
    return double.tryParse(raw);
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final picked = await pickAppDate(
      context: context,
      initial: _start ?? DateTime.now(),
      first: DateTime(2015),
      last: DateTime(DateTime.now().year + 3),
    );
    if (picked == null) return;
    setState(() {
      _start = picked;
      // An end before the start is nonsense; drag it along.
      if (_end != null && _end!.isBefore(picked)) _end = picked;
    });
  }

  Future<void> _pickEnd() async {
    final picked = await pickAppDate(
      context: context,
      initial: _end ?? _start ?? DateTime.now(),
      first: _start ?? DateTime(2015),
      last: DateTime(DateTime.now().year + 3),
    );
    if (picked != null) setState(() => _end = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    final Trip saved;
    if (_isEditing) {
      saved = widget.trip!.copyWith(
        name: _name.text.trim(),
        note: _note.text.trim(),
        startDate: _start,
        clearStartDate: _start == null,
        endDate: _end,
        clearEndDate: _end == null,
        targetPerHead: _targetValue,
        clearTarget: _targetValue == null,
      );
      await state.updateTrip(saved);
    } else {
      saved = await state.addTrip(
        name: _name.text,
        note: _note.text,
        startDate: _start,
        endDate: _end,
        targetPerHead: _targetValue,
        // The organiser is on their own trip. They can take themselves off
        // if they are only arranging it for others.
        members: const [TripMember(friendId: kTripSelfId)],
      );
    }
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final symbol = AppScope.of(context).settings.currencySymbol;
    final insets = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isEditing ? 'Edit trip' : 'Plan a trip',
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                _isEditing
                    ? 'The people and the money stay as they are.'
                    : 'Name it now — people and advances come next.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _name,
                autofocus: !_isEditing,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Where to?',
                  hintText: 'Pokhara, Dashain break',
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Give the trip a name' : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickStart,
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(
                        _start == null ? 'From' : context.friendly(_start!),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickEnd,
                      icon: const Icon(Icons.event_rounded, size: 16),
                      label: Text(
                        _end == null ? 'To' : context.friendly(_end!),
                      ),
                    ),
                  ),
                  if (_start != null || _end != null)
                    IconButton(
                      tooltip: 'Clear dates',
                      onPressed: () => setState(() {
                        _start = null;
                        _end = null;
                      }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _target,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Advance per person (optional)',
                  prefixText: '$symbol ',
                  helperText:
                      'What everyone is asked to put in up front. Sets what '
                      '"paid up" means.',
                  helperMaxLines: 2,
                ),
                validator: (_) {
                  final raw = _target.text.replaceAll(',', '').trim();
                  if (raw.isEmpty) return null;
                  final v = double.tryParse(raw);
                  return v == null || v <= 0
                      ? 'Enter an amount, or leave it blank'
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Bus leaves 6am from Kalanki',
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(_isEditing ? 'Save changes' : 'Create trip'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
