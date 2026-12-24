import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/export/excel_export.dart';
import 'package:hisabh/export/ledger_summary.dart';
import 'package:hisabh/app.dart';
import 'package:hisabh/export/export_service.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/theme/app_theme.dart';
import 'package:hisabh/ui/widgets/share_cards.dart';

Future<AppState> _stateWithLedger() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();

  final ram = await state.addFriend('Ramesh Thapa');
  final sita = await state.addFriend('Sita Gurung');

  await state.addLedgerEntry(
    friendId: ram.id,
    kind: LedgerKind.lent,
    amount: 5000,
    date: DateTime(2026, 8, 1),
    note: 'Emergency cash',
  );
  await state.addLedgerEntry(
    friendId: ram.id,
    kind: LedgerKind.received,
    amount: 2000,
    date: DateTime(2026, 8, 20),
  );
  await state.addLedgerEntry(
    friendId: sita.id,
    kind: LedgerKind.borrowed,
    amount: 1200,
    date: DateTime(2026, 8, 10),
    note: 'Covered my taxi',
  );
  return state;
}

/// The library normalises a whole double back to an int on decode, so cells
/// are checked for being numeric rather than for one exact class.
num _number(CellValue? cell) {
  if (cell is DoubleCellValue) return cell.value;
  if (cell is IntCellValue) return cell.value;
  fail('expected a numeric cell, got ${cell.runtimeType}');
}

String _text(CellValue? cell) {
  expect(cell, isA<TextCellValue>());
  return (cell! as TextCellValue).value.toString();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ledger summary', () {
    test('totals by kind and nets out', () async {
      final state = await _stateWithLedger();
      final summary = LedgerSummary.from(state);

      final ram = summary.rows.firstWhere(
        (r) => r.friend.name == 'Ramesh Thapa',
      );
      expect(ram.lent, 5000);
      expect(ram.received, 2000);
      expect(ram.net, 3000);
      expect(ram.status, 'Coming back');

      final sita = summary.rows.firstWhere(
        (r) => r.friend.name == 'Sita Gurung',
      );
      expect(sita.borrowed, 1200);
      expect(sita.net, -1200);
      expect(sita.status, 'To return');

      expect(summary.totalReceivable, 3000);
      expect(summary.totalPayable, 1200);
      expect(summary.net, 1800);
    });
  });

  group('excel export', () {
    test(
      'produces a workbook that reads back with the right numbers',
      () async {
        final state = await _stateWithLedger();
        final bytes = LedgerExcel.build(state);

        // Round-trip: if the encoding were malformed this throws rather than
        // handing back a file that only fails once someone opens it.
        final book = Excel.decodeBytes(bytes);
        expect(
          book.tables.keys,
          containsAll([LedgerExcel.summarySheet, LedgerExcel.entriesSheet]),
        );
        // The library's default sheet should not be left in the file.
        expect(book.tables.keys, hasLength(2));

        final summary = book.tables[LedgerExcel.summarySheet]!;
        expect(_text(summary.rows.first.first?.value), 'Friend');
        // Currency symbol belongs in the header, not glued to each number.
        expect(_text(summary.rows.first[1]?.value), contains('Rs'));

        num numAt(Sheet s, int row, int col) =>
            _number(s.rows[row][col]?.value);

        final ramRow = summary.rows.indexWhere(
          (r) =>
              r.first?.value is TextCellValue &&
              (r.first!.value as TextCellValue).value.toString() ==
                  'Ramesh Thapa',
        );
        expect(ramRow, greaterThan(0));
        expect(numAt(summary, ramRow, 1), 5000); // lent
        expect(numAt(summary, ramRow, 2), 2000); // got back
        expect(numAt(summary, ramRow, 5), 3000); // net

        // Last row is the bold total.
        final last = summary.rows.length - 1;
        expect(_text(summary.rows[last].first?.value), 'Total');
        expect(numAt(summary, last, 1), 5000);
        expect(numAt(summary, last, 5), 1800);

        final entries = book.tables[LedgerExcel.entriesSheet]!;
        // Header plus the three entries.
        expect(entries.rows, hasLength(4));
        // The signed column sums to the overall net on its own.
        final signed = [
          for (var r = 1; r < entries.rows.length; r++) numAt(entries, r, 4),
        ];
        expect(signed.reduce((a, b) => a + b), 1800);
      },
    );

    test('amounts are numbers, not strings', () async {
      final state = await _stateWithLedger();
      final book = Excel.decodeBytes(LedgerExcel.build(state));
      final summary = book.tables[LedgerExcel.summarySheet]!;
      for (var r = 1; r < summary.rows.length; r++) {
        for (var c = 1; c <= 5; c++) {
          final cell = summary.rows[r][c]?.value;
          expect(
            cell is DoubleCellValue || cell is IntCellValue,
            isTrue,
            reason:
                'row $r column $c should stay summable in Excel, '
                'got ${cell.runtimeType}',
          );
        }
      }
    });

    test('an empty ledger still produces a valid workbook', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();

      final book = Excel.decodeBytes(LedgerExcel.build(state));
      final summary = book.tables[LedgerExcel.summarySheet]!;
      // Header and a zeroed total row.
      expect(summary.rows, hasLength(2));
      expect(_text(summary.rows.last.first?.value), 'Total');
    });
  });

  group('image export', () {
    /// Mirrors the preview page's layout: the card is laid out at its own
    /// fixed width and full height inside scroll views, which is what lets the
    /// capture come out whole.
    Future<Uint8List> capture(
      WidgetTester tester,
      AppState state,
      Widget card,
    ) async {
      final key = GlobalKey();
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: RepaintBoundary(key: key, child: card),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // toImage() is real engine work, so it has to run outside the test
      // binding's fake async or it deadlocks.
      final bytes = await tester.runAsync(
        () => ExportService.capturePng(key, pixelRatio: 1),
      );
      expect(bytes, isNotNull);
      expect(bytes!, isNotEmpty);
      // A real PNG, not just any bytes.
      expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
      return bytes;
    }

    /// Dimensions straight out of the PNG's IHDR chunk — decoding through the
    /// engine would need frames pumped, which the capture path does not.
    (int, int) sizeOf(Uint8List png) {
      int be32(int at) =>
          (png[at] << 24) |
          (png[at + 1] << 16) |
          (png[at + 2] << 8) |
          png[at + 3];
      return (be32(16), be32(20));
    }

    testWidgets('the whole list comes out taller than the screen', (
      tester,
    ) async {
      final state = await _stateWithLedger();
      final (width, height) = sizeOf(
        await capture(
          tester,
          state,
          LedgerShareCard(summary: LedgerSummary.from(state)),
        ),
      );

      // Laid out at its own fixed width, not the 400pt screen's.
      expect(width, kShareCardWidth.round());
      expect(height, greaterThan(200));
    });

    testWidgets('one person comes out at the same fixed width', (tester) async {
      final state = await _stateWithLedger();
      final row = LedgerSummary.from(state).rows.first;
      final (width, height) = sizeOf(
        await capture(tester, state, FriendShareCard(row: row)),
      );

      expect(width, kShareCardWidth.round());
      expect(height, greaterThan(200));
    });

    testWidgets('a long list is capped and says so', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState();
      await state.load();
      for (var i = 0; i < kShareCardMaxRows + 5; i++) {
        final f = await state.addFriend('Friend $i');
        await state.addLedgerEntry(
          friendId: f.id,
          kind: LedgerKind.lent,
          amount: 100,
          date: DateTime(2026, 8, 1),
        );
      }

      final summary = LedgerSummary.from(state);
      expect(summary.rows, hasLength(kShareCardMaxRows + 5));

      final key = GlobalKey();
      await tester.pumpWidget(
        AppScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: RepaintBoundary(
                    key: key,
                    child: LedgerShareCard(summary: summary),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('not', findRichText: true), findsWidgets);
      expect(find.textContaining('5 more people'), findsOneWidget);
    });
  });

  group('friends sheet view', () {
    testWidgets('has no selection checkboxes and opens one friend at a time', (
      tester,
    ) async {
      final state = await _stateWithLedger();
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Friends'));
      await tester.pumpAndSettle();

      // Switch to the spreadsheet view.
      await tester.tap(find.byTooltip('Sheet view'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);

      // DataRow.onSelectChanged would put a checkbox on every row plus a
      // select-all in the header, and that select-all fired the callback once
      // per row — opening every friend at once.
      expect(
        find.descendant(
          of: find.byType(DataTable),
          matching: find.byType(Checkbox),
        ),
        findsNothing,
      );

      await tester.tap(find.text('Ramesh Thapa'));
      await tester.pumpAndSettle();

      // Exactly one detail page, and it is the one that was tapped.
      expect(find.text('Sita Gurung'), findsNothing);
      expect(find.text('Ramesh Thapa'), findsWidgets);
      expect(tester.takeException(), isNull);

      // One pop returns to the list, proving only one route was pushed.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
    });
  });
}
