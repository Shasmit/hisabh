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
import 'widgets/sheets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final settings = state.settings;

    return StatementPage(
      title: 'Settings',
      caption: 'Preferences and backups.',
      children: [
        SectionPair(
          first: StatementSection(
            title: 'Money',
            child: Column(
              children: [
                const Divider(),
                _SettingRow(
                  title: 'Currency symbol',
                  value: settings.currencySymbol,
                  onTap: () => _editCurrency(context, state),
                ),
                _SettingRow(
                  title: 'Monthly budget',
                  subtitle: settings.hasBudget
                      ? null
                      : 'Without one, insights fall back to month-on-month',
                  value: settings.hasBudget
                      ? context.money(settings.monthlyBudget)
                      : 'Not set',
                  onTap: () => showBudgetEditor(context, state),
                ),
                _SettingRow(
                  title: 'Pay day',
                  subtitle: 'Salary is measured late against this',
                  value: 'Day ${settings.expectedPayDay}',
                  onTap: () => _editPayDay(context, state),
                ),
              ],
            ),
          ),
          second: StatementSection(
            title: 'Appearance',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Theme'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'system',
                      label: _SegmentLabel('System'),
                    ),
                    ButtonSegment(
                      value: 'light',
                      label: _SegmentLabel('Light'),
                    ),
                    ButtonSegment(value: 'dark', label: _SegmentLabel('Dark')),
                  ],
                  selected: {settings.themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => state.updateSettings(
                    settings.copyWith(themeMode: s.first),
                  ),
                ),
                const SizedBox(height: 24),
                const FieldLabel('Calendar'),
                SegmentedButton<AppCalendar>(
                  segments: [
                    for (final c in AppCalendar.values)
                      ButtonSegment(
                        value: c,
                        label: _SegmentLabel('${c.label} (${c.abbreviation})'),
                      ),
                  ],
                  selected: {settings.calendar},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => state.updateSettings(
                    settings.copyWith(calendar: s.first),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Changes how dates read and how months are counted. Your '
                  'entries are untouched — ${context.fullDate(DateTime.now())} '
                  'is today either way.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (SmsCapture.isSupported)
          StatementSection(
            title: 'Bank alerts',
            subtitle: 'Turn spending texts into expenses',
            child: _SmsCaptureTile(state: state),
          ),
        StatementSection(
          title: 'Data',
          subtitle: 'Everything is stored on this device only',
          child: Column(
            children: [
              const Divider(),
              _SettingRow(
                title: 'Copy a backup',
                subtitle: 'Full JSON export to the clipboard',
                icon: Icons.copy_rounded,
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
              _SettingRow(
                title: 'Restore from a backup',
                subtitle: 'Merges a JSON export into your data',
                icon: Icons.upload_rounded,
                onTap: () => _importBackup(context, state),
              ),
              _SettingRow(
                title: 'Erase all data',
                icon: Icons.delete_outline_rounded,
                color: context.semantic.negative,
                onTap: () => _confirmClear(context, state),
              ),
            ],
          ),
        ),
        StatementSection(
          title: 'About',
          divider: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppLogo(height: 28),
              const SizedBox(height: 12),
              Text(
                'A personal expense book with a friends ledger and an opinion '
                'of its own. ${pluralize(state.expenses.length, 'expense')} and '
                '${pluralize(state.friends.length, 'friend')} tracked so far.',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _editCurrency(BuildContext context, AppState state) async {
    final value = await showTextPrompt(
      context,
      title: 'Currency symbol',
      label: 'Symbol',
      hint: 'Rs',
      initial: state.settings.currencySymbol,
      maxLength: 4,
      suggestions: const ['Rs', '₹', '\$', '€', '£'],
    );
    if (value != null && value.trim().isNotEmpty) {
      await state.updateSettings(
        state.settings.copyWith(currencySymbol: value.trim()),
      );
    }
  }

  Future<void> _editPayDay(BuildContext context, AppState state) async {
    final value = await showTextPrompt(
      context,
      title: 'Pay day',
      description:
          'Which day of the month you are normally paid. A day past the end '
          'of a short month falls back to its last day.',
      label: 'Day of month',
      initial: '${state.settings.expectedPayDay}',
      keyboardType: TextInputType.number,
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
    final raw = await showTextPrompt(
      context,
      title: 'Restore from a backup',
      description:
          'Records are matched on id, so importing the same file twice will '
          'not duplicate anything.',
      label: 'Backup JSON',
      initial: clip.trimLeft().startsWith('{') ? clip : '',
      hint: 'Paste backup JSON',
      confirmLabel: 'Import',
      maxLines: 8,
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
    builder: (c) => StatementDialog(
      title: 'Skipped records',
      description:
          'Everything else was imported. These came from an older or '
          'hand-edited file and were left out.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final problem in problems.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '• ${problem.section} — ${problem.detail}',
                style: c.text.bodySmall,
              ),
            ),
          if (problems.length > 20)
            Text('…and ${problems.length - 20} more', style: c.text.bodySmall),
        ],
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
      preview: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          '${pluralize(state.expenses.length, 'expense')} · '
          '${pluralize(state.friends.length, 'friend')} · '
          '${pluralize(state.ledger.length, 'ledger entry', 'ledger entries')} · '
          '${pluralize(state.salaries.length, 'salary', 'salaries')}',
          style: context.text.labelMedium,
        ),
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

/// Asks for the monthly budget. Also reached from the overview, where a month
/// without one says so.
Future<void> showBudgetEditor(BuildContext context, AppState state) async {
  final value = await showTextPrompt(
    context,
    title: 'Monthly budget',
    description:
        'A budget sharpens every insight — pace, projections and the health '
        'score all key off it.',
    label: 'Budget',
    hint: '0 to turn it off',
    initial: state.settings.hasBudget
        ? state.settings.monthlyBudget.round().toString()
        : '',
    prefix: '${state.settings.currencySymbol} ',
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
  );
  if (value == null) return;
  await state.updateSettings(
    state.settings.copyWith(monthlyBudget: double.tryParse(value) ?? 0),
  );
}

/// One preference on a ruled line: its name, and what it is set to.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    this.subtitle,
    this.value,
    this.icon = Icons.chevron_right_rounded,
    this.color,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final IconData icon;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: EdgeInsets.zero,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 58),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: context.text.titleSmall?.copyWith(color: color),
                  ),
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
            const SizedBox(width: 12),
            if (value != null) AmountColumn(amount: value!),
            const SizedBox(width: 8),
            Icon(
              icon,
              size: 20,
              color: color ?? context.colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    ),
  );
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
              : null,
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

/// Segments share the width equally, so a label shrinks before it wraps out of
/// its pill.
class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}
