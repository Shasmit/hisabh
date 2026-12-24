import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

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
    final semantic = context.semantic;
    final accent = destructive ? semantic.negative : context.colors.primary;
    final accentSurface = destructive
        ? semantic.negativeSurface
        : context.colors.primaryContainer;

    // Scrollable so a long message or a wrapped preview stays reachable
    // rather than overflowing, while short content still hugs its height.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accentSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(height: 16),
          Text(title, style: context.text.titleLarge),
          const SizedBox(height: 6),
          Text(
            message,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          if (preview != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: semantic.subtleBorder),
              ),
              child: preview,
            ),
          ],
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(cancelLabel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  // The destructive action is coloured, not just labelled, so
                  // it does not read as the safe default.
                  style: destructive
                      ? FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: context.colors.surface,
                        )
                      : null,
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(confirmLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
