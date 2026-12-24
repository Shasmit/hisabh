import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Android side of bank-alert capture.
///
/// Android only, and not by choice: iOS gives apps no way to read SMS at all,
/// so there is no permission to ask for and nothing to listen to. On every
/// other platform this reports unsupported and the UI hides the feature.
class SmsCapture {
  const SmsCapture._();

  static const _channel = MethodChannel('hisabh/sms');

  /// Overridable so widget tests can run without a platform behind them.
  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool get isSupported =>
      debugSupportedOverride ?? (!kIsWeb && Platform.isAndroid);

  static Future<bool> hasPermission() => _call('hasPermission');

  /// Shows the OS dialog. Resolves false if the user declines, and also if
  /// Android has stopped showing the dialog because they declined twice.
  static Future<bool> requestPermission() => _call('requestPermission');

  static Future<bool> isPermanentlyDenied() => _call('isPermanentlyDenied');

  /// Inbox messages newer than [since], newest last.
  ///
  /// The live receiver misses anything that arrives while the OS has the app
  /// killed, which is routine on skins that manage background apps hard, so
  /// every open re-reads the recent inbox and lets dedupe sort it out.
  static Future<List<Map<String, dynamic>>> readInbox(DateTime since) async {
    if (!isSupported) return const [];
    try {
      final raw = await _channel.invokeListMethod<Object?>('readInbox', {
        'since': since.millisecondsSinceEpoch,
      });
      return (raw ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(Map<String, dynamic>.from)
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      debugPrint('SMS capture: readInbox failed — ${e.message}');
      return const [];
    }
  }

  /// Opens this app's page in system settings, the only route back once
  /// Android has stopped asking.
  static Future<bool> openSettings() => _call('openSettings');

  static Future<bool> _call(String method) async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      // An older install of the app, or a platform without the channel.
      return false;
    } on PlatformException catch (e) {
      debugPrint('SMS capture: $method failed — ${e.message}');
      return false;
    }
  }
}
