import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../sms/sms_permission.dart';
import '../theme/app_theme.dart';
import '../utils/calendar.dart';
import '../utils/formatters.dart';
import 'widgets/app_logo.dart';
import 'widgets/common.dart';
import 'widgets/confirm_sheet.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final settings = state.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          const SectionHeader(title: 'Money'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.currency_exchange_rounded),
                  title: const Text('Currency symbol'),
                  subtitle: Text(settings.currencySymbol),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _editCurrency(context, state),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.savings_rounded),
                  title: const Text('Monthly budget'),
                  subtitle: Text(
                    settings.hasBudget
                        ? context.money(settings.monthlyBudget)
                        : 'Not set — insights fall back to month-on-month',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _editBudget(context, state),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.event_available_rounded),
                  title: const Text('Pay day'),
                  subtitle: Text(
                    'Day ${settings.expectedPayDay} of the month — salary is '
                    'measured late against this',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _editPayDay(context, state),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Appearance'),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme', style: context.text.bodyMedium),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'system',
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: 'light',
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: 'dark',
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode_rounded, size: 16),
                    ),
                  ],
                  selected: {settings.themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => state.updateSettings(
                    settings.copyWith(themeMode: s.first),
                  ),
                ),
                const SizedBox(height: 18),
                Text('Calendar', style: context.text.bodyMedium),
                const SizedBox(height: 4),
                Text(
                  'Changes how dates read and how months are counted. Your '
                  'entries are untouched — ${context.fullDate(DateTime.now())} '
                  'is today either way.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                SegmentedButton<AppCalendar>(
                  segments: [
                    for (final c in AppCalendar.values)
                      ButtonSegment(
                        value: c,
                        label: Text('${c.label} (${c.abbreviation})'),
                      ),
                  ],
                  selected: {settings.calendar},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => state.updateSettings(
                    settings.copyWith(calendar: s.first),
                  ),
                ),
              ],
            ),
          ),
          if (SmsCapture.isSupported) ...[
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Bank alerts',
              subtitle: 'Turn spending texts into expenses',
            ),
            AppCard(child: _SmsCaptureTile(state: state)),
          ],
          const SizedBox(height: 22),
          const SectionHeader(
            title: 'Data',
            subtitle: 'Everything is stored on this device only',
          ),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.download_rounded),
                  title: const Text('Copy a backup'),
                  subtitle: const Text('Full JSON export to the clipboard'),
                  onTap: () async {
                    final json = await state.store.exportJson();
                    await Clipboard.setData(ClipboardData(text: json));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Backup copied')),
                      );
                    }
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.upload_rounded),
                  title: const Text('Restore from a backup'),
                  subtitle: const Text('Merges a JSON export into your data'),
                  onTap: () => _importBackup(context, state),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_rounded,
                    color: context.semantic.negative,
                  ),
                  title: Text(
                    'Erase all data',
                    style: TextStyle(color: context.semantic.negative),
                  ),
                  onTap: () => _confirmClear(context, state),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'About'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppLogo(height: 30),
                const SizedBox(height: 10),
                Text(
                  'A personal expense book with a friends ledger and an opinion '
                  'of its own. ${pluralize(state.expenses.length, 'expense')} and '
                  '${pluralize(state.friends.length, 'friend')} tracked so far.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editCurrency(BuildContext context, AppState state) async {
    final controller = TextEditingController(
      text: state.settings.currencySymbol,
    );
    final value = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Currency symbol'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 4,
              decoration: const InputDecoration(hintText: 'Rs'),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final s in ['Rs', '₹', '\$', '€', '£'])
                  ActionChip(
                    label: Text(s),
                    onPressed: () => Navigator.pop(c, s),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value != null && value.trim().isNotEmpty) {
      await state.updateSettings(
        state.settings.copyWith(currencySymbol: value.trim()),
      );
    }
  }

  Future<void> _editBudget(BuildContext context, AppState state) async {
    final controller = TextEditingController(
      text: state.settings.hasBudget
          ? state.settings.monthlyBudget.round().toString()
          : '',
    );
    final value = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Monthly budget'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                prefixText: '${state.settings.currencySymbol} ',
                hintText: '0 to turn it off',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'A budget sharpens every insight — pace, projections and the '
              'health score all key off it.',
              style: c.text.bodySmall?.copyWith(
                color: c.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value == null) return;
    await state.updateSettings(
      state.settings.copyWith(monthlyBudget: double.tryParse(value) ?? 0),
    );
  }

  Future<void> _editPayDay(BuildContext context, AppState state) async {
    final controller = TextEditingController(
      text: '${state.settings.expectedPayDay}',
    );
    final value = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Pay day'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Which day of the month you are normally paid. A day past the '
              'end of a short month falls back to its last day.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Day of month'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value == null) return;
    final day = int.tryParse(value.trim());
    if (day == null) return;
    await state.updateSettings(
      state.settings.copyWith(expectedPayDay: day.clamp(1, 32)),
    );
  }

  Future<void> _importBackup(BuildContext context, AppState state) async {
    // The export writes to the clipboard, so start there — but keep the field
    // editable for a backup that arrived some other way.
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!context.mounted) return;
    final controller = TextEditingController(
      text: clip.trimLeft().startsWith('{') ? clip : '',
    );
    final raw = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Restore from a backup'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Records are matched on id, so importing the same file twice '
              'will not duplicate anything.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              maxLines: 8,
              minLines: 4,
              style: context.text.bodySmall,
              decoration: const InputDecoration(hintText: 'Paste backup JSON'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (raw == null || raw.trim().isEmpty) return;

    ImportResult? result;
    String message;
    try {
      result = await state.importJson(raw);
      message = result.summary;
    } on FormatException catch (e) {
      message = 'Import failed: ${e.message}';
    }
    if (!context.mounted) return;
    final problems = result?.problems ?? const <ImportProblem>[];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        // A skip is easy to miss in a snackbar that disappears, so hold it
        // longer and offer the list of what was left behind.
        duration: Duration(seconds: problems.isEmpty ? 4 : 8),
        action: problems.isEmpty
            ? null
            : SnackBarAction(
                label: 'Details',
                onPressed: () => _showSkipped(context, problems),
              ),
      ),
    );
  }

  /// Lists exactly what the importer could not read, so a stale section can be
  /// fixed by hand instead of guessed at.
  Future<void> _showSkipped(
    BuildContext context,
    List<ImportProblem> problems,
  ) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Skipped records'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Everything else was imported. These came from an older or '
              'hand-edited file and were left out:',
              style: c.text.bodySmall,
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final problem in problems.take(20))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '• ${problem.section} — ${problem.detail}',
                        style: c.text.bodySmall,
                      ),
                    ),
                  if (problems.length > 20)
                    Text(
                      '…and ${problems.length - 20} more',
                      style: c.text.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  Future<void> _confirmClear(BuildContext context, AppState state) async {
    final ok = await showConfirmSheet(
      context,
      title: 'Erase everything?',
      message:
          'All of it is deleted from this device. There is no undo — copy a '
          'backup first if you might want it.',
      confirmLabel: 'Erase',
      icon: Icons.delete_forever_rounded,
      // The counts make the scale of it concrete in a way prose does not.
      preview: Text(
        '${pluralize(state.expenses.length, 'expense')} · '
        '${pluralize(state.friends.length, 'friend')} · '
        '${pluralize(state.ledger.length, 'ledger entry', 'ledger entries')} · '
        '${pluralize(state.salaries.length, 'salary', 'salaries')}',
        style: context.text.bodySmall,
      ),
    );
    if (!ok) return;
    await state.clearAll();
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('All data erased')));
    }
  }
}

/// The switch that turns bank-alert reading on, and the honest explanation of
/// what it does. Kept stateful so the OS dialog can be awaited without the
/// whole settings page rebuilding underneath it.
class _SmsCaptureTile extends StatefulWidget {
  const _SmsCaptureTile({required this.state});

  final AppState state;

  @override
  State<_SmsCaptureTile> createState() => _SmsCaptureTileState();
}

class _SmsCaptureTileState extends State<_SmsCaptureTile> {
  bool _busy = false;

  /// Whether the OS currently grants what the feature needs. Tracked
  /// separately from the setting because the two drift apart: the user can
  /// revoke in system settings, and an update that asks for one more
  /// permission leaves an old "on" switch half-granted.
  bool _permitted = true;

  @override
  void initState() {
    super.initState();
    _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    final ok = await SmsCapture.hasPermission();
    if (mounted) setState(() => _permitted = ok);
  }

  Future<void> _toggle(bool on) async {
    if (!on) {
      await widget.state.updateSettings(
        widget.state.settings.copyWith(smsCaptureEnabled: false),
      );
      return;
    }

    setState(() => _busy = true);
    final granted = await SmsCapture.requestPermission();
    if (!mounted) return;
    setState(() => _busy = false);

    if (mounted) setState(() => _permitted = granted);

    if (granted) {
      await widget.state.updateSettings(
        widget.state.settings.copyWith(smsCaptureEnabled: true),
      );
      // Anything already sitting in the inbox counts from the moment the
      // feature is switched on, so the user sees it without waiting for the
      // next transaction.
      await widget.state.ingestBankAlerts();
      return;
    }

    // Android stops showing the dialog after two refusals, so a plain "denied"
    // message would leave the user with no way forward.
    final stuck = await SmsCapture.isPermanentlyDenied();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          stuck
              ? 'Android is no longer asking. Allow SMS in system settings.'
              : 'Permission declined — bank alerts stay off.',
        ),
        action: stuck
            ? SnackBarAction(
                label: 'Settings',
                onPressed: SmsCapture.openSettings,
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.state.settings.smsCaptureEnabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: on,
          onChanged: _busy ? null : _toggle,
          secondary: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sms_rounded),
          title: const Text('Read bank alerts'),
          subtitle: const Text('Suggest expenses from your bank\'s texts'),
        ),
        if (on && !_permitted) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: context.semantic.warning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Switched on, but Android is not granting SMS access right '
                  'now. Nothing is being read until it is.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.semantic.warning,
                  ),
                ),
              ),
              TextButton(
                onPressed: _busy ? null : () => _toggle(true),
                child: const Text('Fix'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 6),
        Text(
          'Messages are read on this phone and never leave it. Only texts that '
          'look like a debit are used, and nothing is recorded until you '
          'confirm it — you can change the name and category first. Money '
          'coming in, refunds and OTPs are ignored.',
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
