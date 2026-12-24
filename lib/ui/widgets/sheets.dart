import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import 'chips.dart';
import 'statement.dart';

/// The dark title area every sheet and dialog opens with.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.description,
    this.closeTooltip,
    this.onClose,
    this.action,
  });

  final String title;
  final String? description;

  /// Set to show a close button; its [onClose] may be null while saving.
  final String? closeTooltip;
  final VoidCallback? onClose;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppPalette.ink,
    child: Theme(
      data: AppTheme.masthead,
      child: Material(
        type: MaterialType.transparency,
        child: Builder(
          builder: (context) => Padding(
            padding: EdgeInsets.fromLTRB(
              kGutter,
              10,
              closeTooltip == null ? kGutter : 6,
              18,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            textScaler: displayScaler(context),
                            style: context.text.headlineSmall,
                          ),
                        ),
                      ),
                    ),
                    ?action,
                    if (closeTooltip != null)
                      IconButton(
                        tooltip: closeTooltip,
                        onPressed: onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
                if (description != null)
                  Padding(
                    padding: EdgeInsets.only(
                      right: closeTooltip == null ? 0 : kGutter,
                    ),
                    child: Text(
                      description!,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A bottom sheet holding a form: dark title area, pale scrolling body, and
/// the action pinned underneath so the keyboard never hides it.
class FormSheet extends StatelessWidget {
  const FormSheet({
    super.key,
    required this.title,
    this.description,
    required this.children,
    this.footer,
    this.formKey,
  });

  final String title;
  final String? description;
  final List<Widget> children;
  final Widget? footer;
  final GlobalKey<FormState>? formKey;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: title,
          description: description,
          closeTooltip: 'Cancel',
          onClose: () => Navigator.pop(context),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(kGutter, 22, kGutter, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        if (footer != null) SheetFooter(child: footer!),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: formKey == null ? body : Form(key: formKey, child: body),
    );
  }
}

class SheetFooter extends StatelessWidget {
  const SheetFooter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border(top: BorderSide(color: context.statement.strongLine)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kGutter, 12, kGutter, 0),
        child: child,
      ),
    ),
  );
}

/// Names a group of controls that has no label of its own.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: action == null ? 10 : 2),
    child: Row(
      children: [
        Expanded(child: Text(text, style: context.text.labelLarge)),
        ?action,
      ],
    ),
  );
}

/// The one figure a form is about, set large.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.symbol,
    required this.validator,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String symbol;
  final FormFieldValidator<String> validator;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _field(context),
  );

  Widget _field(BuildContext context) {
    // A long figure steps down in size, so the front of it is not scrolled
    // out of sight.
    final length = controller.text.length;
    final base = context.text.displaySmall!;
    final figure = length > 8
        ? base.copyWith(fontSize: base.fontSize! * (length > 11 ? 0.62 : 0.78))
        : base;
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      style: figure,
      decoration: InputDecoration(
        labelText: 'Amount',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: '0',
        hintStyle: figure.copyWith(color: context.statement.strongLine),
        prefixText: '$symbol ',
        prefixStyle: context.text.titleLarge?.copyWith(
          color: context.colors.onSurfaceVariant,
          fontWeight: FontWeight.w400,
        ),
      ),
      validator: validator,
    );
  }
}

/// A dialog with the same dark title area as the sheets.
class StatementDialog extends StatelessWidget {
  const StatementDialog({
    super.key,
    required this.title,
    this.description,
    this.content,
    required this.actions,
  });

  final String title;
  final String? description;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: title, description: description),
          if (content != null)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(kGutter, 22, kGutter, 0),
                child: content,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(kGutter, 18, kGutter, 18),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              overflowSpacing: 4,
              children: actions,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Asks for one line of text. Returns null when backed out of.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  String? description,
  required String label,
  String initial = '',
  String? hint,
  String? prefix,
  String confirmLabel = 'Save',
  int? maxLength,
  int maxLines = 1,
  TextInputType? keyboardType,
  List<TextInputFormatter>? inputFormatters,
  TextCapitalization capitalization = TextCapitalization.none,
  List<String> suggestions = const [],
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextPrompt(
    title: title,
    description: description,
    label: label,
    initial: initial,
    hint: hint,
    prefix: prefix,
    confirmLabel: confirmLabel,
    maxLength: maxLength,
    maxLines: maxLines,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    capitalization: capitalization,
    suggestions: suggestions,
  ),
);

/// The "someone who is not on the list yet" prompt, shared by every picker.
Future<String?> showAddFriendPrompt(BuildContext context) => showTextPrompt(
  context,
  title: 'Add a friend',
  label: 'Name',
  confirmLabel: 'Add',
  capitalization: TextCapitalization.words,
);

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.description,
    required this.label,
    required this.initial,
    required this.hint,
    required this.prefix,
    required this.confirmLabel,
    required this.maxLength,
    required this.maxLines,
    required this.keyboardType,
    required this.inputFormatters,
    required this.capitalization,
    required this.suggestions,
  });

  final String title;
  final String? description;
  final String label;
  final String initial;
  final String? hint;
  final String? prefix;
  final String confirmLabel;
  final int? maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization capitalization;

  /// One-tap answers.
  final List<String> suggestions;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StatementDialog(
    title: widget.title,
    description: widget.description,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          maxLength: widget.maxLength,
          minLines: widget.maxLines > 1 ? 4 : null,
          maxLines: widget.maxLines,
          keyboardType: widget.keyboardType,
          inputFormatters: widget.inputFormatters,
          textCapitalization: widget.capitalization,
          style: widget.maxLines > 1 ? context.text.labelMedium : null,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            prefixText: widget.prefix,
            alignLabelWithHint: widget.maxLines > 1,
          ),
          onSubmitted: widget.maxLines > 1
              ? null
              : (v) => Navigator.pop(context, v),
        ),
        if (widget.suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ChipGroup(
              children: [
                for (final s in widget.suggestions)
                  ActionChip(
                    label: Text(s),
                    onPressed: () => Navigator.pop(context, s),
                  ),
              ],
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

/// One line in [showOptionsSheet].
class SheetOption<T> {
  const SheetOption({
    required this.value,
    required this.icon,
    required this.title,
    this.subtitle,
    this.enabled = true,
  });

  final T value;
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool enabled;
}

/// A short list of things to do next, one of which is returned.
Future<T?> showOptionsSheet<T>(
  BuildContext context, {
  required String title,
  required List<SheetOption<T>> options,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(
        title: title,
        closeTooltip: 'Cancel',
        onClose: () => Navigator.pop(context),
      ),
      Flexible(
        child: SingleChildScrollView(
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                for (final o in options)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: o == options.last
                          ? null
                          : Border(
                              bottom: BorderSide(
                                color: context.semantic.subtleBorder,
                              ),
                            ),
                    ),
                    child: ListTile(
                      minTileHeight: 64,
                      enabled: o.enabled,
                      leading: Icon(o.icon, size: 21),
                      title: Text(o.title),
                      subtitle: o.subtitle == null ? null : Text(o.subtitle!),
                      onTap: () => Navigator.pop(context, o.value),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  ),
);

/// Two footer buttons of equal width, or one above the other when their labels
/// would otherwise break mid-word.
class FooterPair extends StatelessWidget {
  const FooterPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => isTight(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [first, const SizedBox(height: 8), second],
        )
      : Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
}
