import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Turning in-app data into a file the user can keep or send on.
class ExportService {
  const ExportService._();

  /// Renders the subtree under [key] to a PNG.
  ///
  /// The boundary is captured at its full laid-out size, so a list taller than
  /// the screen comes out whole rather than cropped to the viewport — provided
  /// it was given unbounded height to lay out in.
  static Future<Uint8List> capturePng(
    GlobalKey key, {
    double pixelRatio = 3,
  }) async {
    final object = key.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) {
      throw StateError('Nothing to capture — the card is not on screen yet.');
    }
    // Capturing before the first paint yields a blank image, so say so rather
    // than writing out an empty card. Callers show the boundary on screen, so
    // by the time the share button can be pressed it has painted.
    if (object.debugNeedsPaint) {
      throw StateError('The card has not finished drawing yet — try again.');
    }
    final image = await object.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) {
      throw StateError('The image could not be encoded.');
    }
    return data.buffer.asUint8List();
  }

  /// Writes [bytes] to a temporary file and opens the system share sheet.
  ///
  /// Temporary rather than permanent on purpose: the share sheet is what puts
  /// the file somewhere the user chose, and leaving copies in app storage they
  /// cannot browse to is just litter.
  ///
  /// [text] rides along as the message body where the target app has one —
  /// a WhatsApp caption, a mail body — so a note the user typed onto the card
  /// is already written out for them on the other side too.
  static Future<void> share({
    required List<int> bytes,
    required String filename,
    required String mimeType,
    String? subject,
    String? text,
    Rect? originRect,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: subject,
        text: text,
        sharePositionOrigin: originRect,
      ),
    );
  }

  /// A filename that sorts by date and cannot collide within a second.
  static String stamped(String base, String extension) {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '$base-${n.year}${two(n.month)}${two(n.day)}'
        '-${two(n.hour)}${two(n.minute)}${two(n.second)}.$extension';
  }

  static const xlsxMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  static const pngMime = 'image/png';
}
