import 'package:excel/excel.dart';

import '../data/app_state.dart';
import '../utils/calendar.dart';
import '../utils/formatters.dart';
import 'ledger_summary.dart';

/// Builds the money-between-friends khata as a real .xlsx workbook.
///
/// Two sheets: a per-friend summary that adds up, and every individual entry
/// behind it. Amounts are written as numbers, not preformatted strings, so
/// they stay sortable and summable once opened.
class LedgerExcel {
  const LedgerExcel._();

  static const summarySheet = 'Summary';
  static const entriesSheet = 'Entries';

  static List<int> build(AppState state, {LedgerSummary? summary}) {
    final data = summary ?? LedgerSummary.from(state);
    final cal = state.settings.calendar;
    final excel = Excel.createExcel();

    _writeSummary(excel, data);
    _writeEntries(excel, state, data, cal);

    // createExcel() seeds a default sheet; drop it so the file opens on ours.
    final defaults = excel.tables.keys
        .where((k) => k != summarySheet && k != entriesSheet)
        .toList();
    for (final name in defaults) {
      excel.delete(name);
    }
    excel.setDefaultSheet(summarySheet);

    final bytes = excel.encode();
    if (bytes == null) {
      throw StateError('The spreadsheet could not be encoded.');
    }
    return bytes;
  }

  /// `Rs` on its own is not a currency code Excel understands, so the symbol
  /// goes in the header and the cells stay plain numbers.
  static String _amountHeader(String label, String symbol) =>
      '$label ($symbol)';

  static void _writeSummary(Excel excel, LedgerSummary data) {
    final sheet = excel[summarySheet];
    final header = CellStyle(bold: true);
    final symbol = data.currencySymbol;

    sheet.appendRow([
      TextCellValue('Friend'),
      TextCellValue(_amountHeader('You covered', symbol)),
      TextCellValue(_amountHeader('Got back', symbol)),
      TextCellValue(_amountHeader('They covered', symbol)),
      TextCellValue(_amountHeader('Repaid', symbol)),
      TextCellValue(_amountHeader('Net', symbol)),
      TextCellValue('Status'),
    ]);
    for (var c = 0; c < 7; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
              .cellStyle =
          header;
    }

    for (final row in data.rows) {
      sheet.appendRow([
        TextCellValue(row.friend.name),
        DoubleCellValue(row.lent),
        DoubleCellValue(row.received),
        DoubleCellValue(row.borrowed),
        DoubleCellValue(row.paid),
        DoubleCellValue(row.net),
        TextCellValue(row.status),
      ]);
    }

    sheet.appendRow([
      TextCellValue('Total'),
      DoubleCellValue(data.totalLent),
      DoubleCellValue(data.totalReceived),
      DoubleCellValue(data.totalBorrowed),
      DoubleCellValue(data.totalPaid),
      DoubleCellValue(data.net),
      TextCellValue(''),
    ]);
    final totalRow = data.rows.length + 1;
    for (var c = 0; c < 7; c++) {
      sheet
              .cell(
                CellIndex.indexByColumnRow(columnIndex: c, rowIndex: totalRow),
              )
              .cellStyle =
          header;
    }

    sheet.setColumnWidth(0, 22);
    for (var c = 1; c < 6; c++) {
      sheet.setColumnWidth(c, 14);
    }
    sheet.setColumnWidth(6, 12);
  }

  static void _writeEntries(
    Excel excel,
    AppState state,
    LedgerSummary data,
    AppCalendar cal,
  ) {
    final sheet = excel[entriesSheet];
    final header = CellStyle(bold: true);
    final symbol = data.currencySymbol;

    sheet.appendRow([
      TextCellValue('Date'),
      TextCellValue('Friend'),
      TextCellValue('Kind'),
      TextCellValue(_amountHeader('Amount', symbol)),
      // Signed so the column sums to the net balance on its own.
      TextCellValue(_amountHeader('Effect on balance', symbol)),
      TextCellValue('Note'),
    ]);
    for (var c = 0; c < 6; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
              .cellStyle =
          header;
    }

    final names = {for (final row in data.rows) row.friend.id: row.friend.name};
    final entries = data.rows.expand((r) => r.balance.entries).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    for (final e in entries) {
      sheet.appendRow([
        TextCellValue(formatFullDate(e.date, cal)),
        TextCellValue(names[e.friendId] ?? 'Unknown'),
        TextCellValue(e.kind.label),
        DoubleCellValue(e.amount),
        DoubleCellValue(e.delta),
        TextCellValue(e.note),
      ]);
    }

    sheet.setColumnWidth(0, 18);
    sheet.setColumnWidth(1, 22);
    sheet.setColumnWidth(2, 16);
    sheet.setColumnWidth(3, 14);
    sheet.setColumnWidth(4, 18);
    sheet.setColumnWidth(5, 30);
  }
}
