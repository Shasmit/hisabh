import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../export/export_service.dart';
import '../theme/app_theme.dart';
import 'widgets/share_cards.dart';

/// Shows the card exactly as it will be exported, with room to add a line of
/// your own and a picture before you send it.
///
/// The card is captured from the live tree rather than rendered offscreen, so
/// what the user approves is literally the thing that gets written out. It is
/// laid out at its fixed [kShareCardWidth] and scrolls in both directions —
/// a repaint boundary is captured at its laid-out size, so this is also what
/// lets a list taller than the screen come out whole instead of cropped.
///
/// [cardBuilder] is called again on every keystroke and every pick, which is
/// what makes the preview honest: there is no separate "what it will look
/// like" path that could drift from the real one.
Future<void> showExportPreview(
  BuildContext context, {
  required String title,
  required Widget Function(ShareExtras extras) cardBuilder,
  required String filenameBase,
  String? subject,
  String noteHint = 'Add a message (optional)',
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _ExportPreviewPage(
        title: title,
        cardBuilder: cardBuilder,
        filenameBase: filenameBase,
        subject: subject,
        noteHint: noteHint,
      ),
    ),
  );
}

class _ExportPreviewPage extends StatefulWidget {
  const _ExportPreviewPage({
    required this.title,
    required this.cardBuilder,
    required this.filenameBase,
    required this.noteHint,
    this.subject,
  });

  final String title;
  final Widget Function(ShareExtras extras) cardBuilder;
  final String filenameBase;
  final String noteHint;
  final String? subject;

  @override
  State<_ExportPreviewPage> createState() => _ExportPreviewPageState();
}

class _ExportPreviewPageState extends State<_ExportPreviewPage> {
  final _boundary = GlobalKey();
  final _note = TextEditingController();
  final _picker = ImagePicker();

  Uint8List? _image;
  bool _busy = false;
  bool _picking = false;

  ShareExtras get _extras => ShareExtras(note: _note.text, image: _image);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    setState(() => _picking = true);
    try {
      // Capped rather than taken at full resolution: the card bounds it to a
      // few hundred points anyway, and a 12MP photo only makes the PNG heavy
      // and the capture slow.
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1400,
        maxHeight: 1400,
        imageQuality: 92,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _image = bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not add that image: $e')));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _chooseSource() async {
    // Dismiss the keyboard first: the picker takes over the screen anyway, and
    // coming back to a raised keyboard over the preview is disorienting.
    FocusScope.of(context).unfocus();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from photos'),
              subtitle: const Text('A saved payment QR, say'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickImage(source);
  }

  Future<void> _share() async {
    FocusScope.of(context).unfocus();
    // A frame for the keyboard to go and the card to settle at its final size
    // before it is captured — otherwise the shrunk layout is what gets caught.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;

    setState(() => _busy = true);
    try {
      final bytes = await ExportService.capturePng(_boundary);
      if (!mounted) return;
      // iPad needs an anchor for the share popover or it throws.
      final box = context.findRenderObject() as RenderBox?;
      await ExportService.share(
        bytes: bytes,
        filename: ExportService.stamped(widget.filenameBase, 'png'),
        mimeType: ExportService.pngMime,
        subject: widget.subject,
        // The note travels as the message body as well as on the card, so it
        // is already typed out in whatever app this lands in.
        text: _extras.hasNote ? _extras.trimmedNote : null,
        originRect: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not share: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Container(
        color: context.colors.surfaceContainerHighest,
        width: double.infinity,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: RepaintBoundary(
                  key: _boundary,
                  child: widget.cardBuilder(_extras),
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: _composer(),
    );
  }

  Widget _composer() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.semantic.subtleBorder)),
      ),
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_image != null) _attachmentStrip(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton.filledTonal(
                  tooltip: _image == null ? 'Add an image' : 'Replace image',
                  onPressed: _picking || _busy ? null : _chooseSource,
                  icon: _picking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _note,
                    enabled: !_busy,
                    minLines: 1,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: widget.noteHint,
                      isDense: true,
                      filled: true,
                      fillColor: context.colors.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _share,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.ios_share_rounded, size: 18),
                label: Text(_busy ? 'Preparing…' : 'Share image'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attachmentStrip() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              _image!,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Image added to the card',
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _image = null),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}
