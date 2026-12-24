import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app.dart';
import 'data/app_state.dart';

/// The Bhadra settlement sheet, put into the ledger so it is there without
/// anyone pasting it in. Temporary: delete this, the asset and its pubspec
/// entry once the khata has been settled.
const _starterKhata = 'assets/data/bhadra-khata.json';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.load();
  await _loadStarterKhata(state);
  // Anything the SMS receiver queued while the app was closed is waiting to be
  // read; the dashboard shows what it finds.
  await state.ingestBankAlerts();
  runApp(HisabhApp(state: state));
}

/// Runs once. The import itself is id-based and so would be harmless to repeat,
/// but the marker is what stops settled or edited entries coming back.
Future<void> _loadStarterKhata(AppState state) async {
  const tag = 'bhadra-khata';
  if (await state.store.isSeeded(tag)) return;
  try {
    await state.importJson(await rootBundle.loadString(_starterKhata));
    await state.store.markSeeded(tag);
  } catch (e) {
    // Never block launch over seed data.
    debugPrint('Could not load the Bhadra khata: $e');
  }
}
