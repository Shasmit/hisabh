import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yaml/yaml.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/theme/app_theme.dart';
import 'package:hisabh/ui/settings_page.dart';
import 'package:hisabh/ui/widgets/app_logo.dart';
import 'package:hisabh/ui/widgets/common.dart';
import 'package:hisabh/utils/formatters.dart';

Future<AppState> _freshState() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bundled assets', () {
    // A renamed or missing font file fails silently at runtime — Flutter just
    // falls back — so the declaration and the files are checked here instead.
    final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as Map;
    final fonts = (pubspec['flutter'] as Map)['fonts'] as List;

    test('every declared font file exists', () {
      final families = <String, List<String>>{};
      for (final f in fonts) {
        families[f['family'] as String] = [
          for (final v in f['fonts'] as List) v['asset'] as String,
        ];
      }
      expect(
        families.keys,
        containsAll([
          AppTheme.fontFamily,
          AppTheme.displayFontFamily,
          AppTheme.numericFontFamily,
          AppTheme.captionFontFamily,
        ]),
      );
      for (final entry in families.entries) {
        for (final asset in entry.value) {
          expect(
            File(asset).existsSync(),
            isTrue,
            reason: '${entry.key} declares a missing $asset',
          );
        }
      }
    });

    test('both logo variants exist and carry no baked background', () {
      for (final path in [
        'assets/images/logo_wordmark.svg',
        'assets/images/logo_wordmark_dark.svg',
      ]) {
        final svg = File(path).readAsStringSync();
        expect(svg, contains('<svg'), reason: path);
        // The source artboard has a full-bleed white rect; in-app the surface
        // behind the mark has to show through instead.
        expect(
          svg,
          isNot(contains('width="1800"')),
          reason: '$path still has the artboard background',
        );
      }
      // The dark variant lifts the lettering off 2.3:1 against the background.
      final dark = File(
        'assets/images/logo_wordmark_dark.svg',
      ).readAsStringSync();
      expect(dark, isNot(contains('#3c4e4d')));
      expect(dark, contains('#789788'), reason: 'the accent should survive');
    });
  });

  group('numeric face', () {
    test('applies to a style without disturbing the rest of it', () {
      const base = TextStyle(
        fontFamily: AppTheme.fontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: Color(0xFF123456),
      );
      final n = base.numeric;
      expect(n.fontFamily, AppTheme.numericFontFamily);
      expect(n.fontSize, 22);
      expect(n.fontWeight, FontWeight.w700);
      expect(n.color, const Color(0xFF123456));
    });

    testWidgets('figures use it and prose does not', (tester) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: DateTime.now(),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      // Summary figures are set in the display face; ledgers stay in mono.
      final tile = tester.widget<StatTile>(find.byType(StatTile).first);
      final value = tester.widget<Text>(
        find.descendant(
          of: find.byWidget(tile),
          matching: find.text(tile.value),
        ),
      );
      expect(value.style?.fontFamily, AppTheme.displayFontFamily);

      // The tile's own label is prose and stays on the body face.
      final label = tester.widget<Text>(
        find.descendant(
          of: find.byWidget(tile),
          matching: find.text(tile.label),
        ),
      );
      expect(label.style?.fontFamily, isNot(AppTheme.displayFontFamily));
    });
  });

  group('app logo', () {
    testWidgets('picks the variant that reads on the theme', (tester) async {
      for (final (mode, asset) in [
        (ThemeMode.light, 'assets/images/logo_wordmark.svg'),
        (ThemeMode.dark, 'assets/images/logo_wordmark_dark.svg'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: const Scaffold(body: Center(child: AppLogo())),
          ),
        );
        await tester.pumpAndSettle();
        final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
        expect(
          (svg.bytesLoader as SvgAssetLoader).assetName,
          asset,
          reason: '$mode',
        );
      }
    });

    testWidgets('shows on the home screen', (tester) async {
      final state = await _freshState();
      await state.addExpense(
        title: 'Momo',
        amount: 450,
        category: ExpenseCategory.food,
        date: DateTime.now(),
      );
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();

      expect(find.byType(AppLogo), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows on the settings screen', (tester) async {
      final state = await _freshState();
      // Pumped on its own: the About card sits at the bottom of a lazy list,
      // so it needs scrolling to, and inside the tab shell the other tabs'
      // scrollables make that ambiguous.
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.dragUntilVisible(
        find.byType(AppLogo),
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AppLogo), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
