import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'sheets.dart';
import 'statement.dart';

/// The app's one confirmation surface.
///
/// A sheet rather than a dialog so it matches the editors it usually follows,
/// and so there is room to show *what* is about to go — a name and an amount
/// are worth more than a sentence when you are about to lose something.
///
/// Returns false when dismissed by tapping away or swiping down, so callers
/// can treat the result as a plain bool.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  String cancelLabel = 'Cancel',
  IconData icon = Icons.delete_outline_rounded,
  bool destructive = true,
  Widget? preview,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    // Without this the sheet is capped near half the screen, and a message
    // plus a preview plus the buttons overflows it on shorter devices.
    isScrollControlled: true,
    builder: (sheetContext) => _ConfirmSheet(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      icon: icon,
      destructive: destructive,
      preview: preview,
    ),
  );
  return result ?? false;
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.icon,
    required this.destructive,
    this.preview,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final IconData icon;
  final bool destructive;
  final Widget? preview;

  @override
  Widget build(BuildContext context) {
    // Scrollable so a long message or a wrapped preview stays reachable
    // rather than overflowing, while short content still hugs its height.
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: title, description: message),
          if (preview != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: kGutter,
                vertical: 8,
              ),
              child: preview,
            ),
          SheetFooter(
            child: FooterPair(
              first: OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(cancelLabel),
              ),
              second: FilledButton.icon(
                // The destructive action is coloured, not just labelled,
                // so it does not read as the safe default.
                style: destructive
                    ? FilledButton.styleFrom(
                        backgroundColor: context.colors.error,
                        foregroundColor: context.colors.onError,
                      )
                    : null,
                onPressed: () => Navigator.pop(context, true),
                icon: Icon(icon, size: 18),
                label: Text(confirmLabel),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
