import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hisabh/app.dart';
import 'package:hisabh/data/app_state.dart';
import 'package:hisabh/export/ledger_summary.dart';
import 'package:hisabh/models/models.dart';
import 'package:hisabh/theme/app_theme.dart';
import 'package:hisabh/ui/widgets/share_cards.dart';

Future<AppState> _stateWithFriends() async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState();
  await state.load();

  final sandip = await state.addFriend('Sandip');
  final sarga = await state.addFriend('Sarga');
  final ankit = await state.addFriend('Ankit');

  await state.addLedgerEntry(
    friendId: sandip.id,
    kind: LedgerKind.lent,
    amount: 500,
    date: DateTime(2026, 8, 1),
  );
  await state.addLedgerEntry(
    friendId: sarga.id,
    kind: LedgerKind.lent,
    amount: 300,
    date: DateTime(2026, 8, 2),
  );
  await state.addLedgerEntry(
    friendId: ankit.id,
    kind: LedgerKind.borrowed,
    amount: 200,
    date: DateTime(2026, 8, 3),
  );
  return state;
}

/// A real 1x1 PNG, so Image.memory has something it can actually decode.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

/// The share cards need the app's theme extensions, so they are pumped inside
/// a real scope rather than a bare MaterialApp.
Future<void> pumpCard(WidgetTester tester, AppState state, Widget card) async {
  await tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: card,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> openExportSheet(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(HisabhApp(state: state));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.groups_outlined));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Export'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Names and amounts appear on the page behind the sheet too, so anything
  /// aimed at the picker has to say so.
  Finder inSheet(String text) =>
      find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

  group('sharing a chosen few', () {
    testWidgets('the export menu offers picking who goes on it', (
      tester,
    ) async {
      final state = await _stateWithFriends();
      await openExportSheet(tester, state);

      expect(find.text('Image of the whole list'), findsOneWidget);
      expect(find.text('Image of chosen friends'), findsOneWidget);
    });

    testWidgets('it opens pre-ticked with what the filter shows', (
      tester,
    ) async {
      final state = await _stateWithFriends();
      await openExportSheet(tester, state);
      await tester.tap(find.text('Image of chosen friends'));
      await tester.pumpAndSettle();

      // No filter applied, so everyone starts ticked.
      expect(find.text('3 people picked'), findsOneWidget);
      expect(find.text('Preview image of 3 people'), findsOneWidget);
    });

    testWidgets('unticking someone keeps them off the image', (tester) async {
      final state = await _stateWithFriends();
      await openExportSheet(tester, state);
      await tester.tap(find.text('Image of chosen friends'));
      await tester.pumpAndSettle();

      await tester.tap(inSheet('Ankit'));
      await tester.pumpAndSettle();
      expect(find.text('2 people picked'), findsOneWidget);

      await tester.tap(find.text('Preview image of 2 people'));
      await tester.pumpAndSettle();

      // The preview is the real card, so the names on it are the proof.
      expect(find.text('Sandip'), findsOneWidget);
      expect(find.text('Sarga'), findsOneWidget);
      expect(find.text('Ankit'), findsNothing);
      expect(find.text('2 people of 3 on the khata'), findsOneWidget);
    });

    testWidgets('the totals follow the selection, not the whole list', (
      tester,
    ) async {
      final state = await _stateWithFriends();
      await openExportSheet(tester, state);
      await tester.tap(find.text('Image of chosen friends'));
      await tester.pumpAndSettle();

      // Everyone: Rs 800 coming back, Rs 200 to return.
      expect(inSheet('Rs 800'), findsOneWidget);

      await tester.tap(inSheet('Sarga'));
      await tester.pumpAndSettle();

      // Without Sarga's 300 it is Rs 500 coming back — and that is the only
      // Rs 800 gone, the page behind still has its own.
      expect(inSheet('Rs 800'), findsNothing);
      expect(inSheet('Rs 500'), findsWidgets);
    });

    testWidgets('picking nobody cannot be confirmed', (tester) async {
      final state = await _stateWithFriends();
      await openExportSheet(tester, state);
      await tester.tap(find.text('Image of chosen friends'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('Nobody picked yet'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Pick at least one'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('sharing everyone still says everyone', (tester) async {
      final state = await _stateWithFriends();
      await openExportSheet(tester, state);
      await tester.tap(find.text('Image of the whole list'));
      await tester.pumpAndSettle();

      expect(find.text('3 people on the khata'), findsOneWidget);
    });
  });

  group('the note and picture on a share card', () {
    testWidgets('a card with nothing added shows no extras panel', (
      tester,
    ) async {
      final state = await _stateWithFriends();
      await pumpCard(
        tester,
        state,
        LedgerShareCard(summary: LedgerSummary.from(state)),
      );

      expect(find.byType(Image), findsNothing);
      expect(find.text('Money between friends'), findsOneWidget);
    });

    testWidgets('a typed note is drawn on the card', (tester) async {
      final state = await _stateWithFriends();
      await pumpCard(
        tester,
        state,
        LedgerShareCard(
          summary: LedgerSummary.from(state),
          extras: const ShareExtras(note: 'Scan the QR to settle up, thanks!'),
        ),
      );

      expect(find.text('Scan the QR to settle up, thanks!'), findsOneWidget);
    });

    testWidgets('whitespace alone does not open a panel', (tester) async {
      final state = await _stateWithFriends();
      const extras = ShareExtras(note: '   \n  ');

      expect(extras.isEmpty, isTrue);
      await pumpCard(
        tester,
        state,
        LedgerShareCard(summary: LedgerSummary.from(state), extras: extras),
      );
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('an attached picture is drawn on the card', (tester) async {
      final state = await _stateWithFriends();
      await pumpCard(
        tester,
        state,
        LedgerShareCard(
          summary: LedgerSummary.from(state),
          extras: ShareExtras(image: _png),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('a single friend card carries them too', (tester) async {
      final state = await _stateWithFriends();
      final row = LedgerSummaryRow.of(state.balances.first);
      await pumpCard(
        tester,
        state,
        FriendShareCard(
          row: row,
          extras: ShareExtras(note: 'Here is my QR', image: _png),
        ),
      );

      expect(find.text('Here is my QR'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });

    test('a picture is bounded so it cannot bury the numbers', () {
      // A guard on the constant itself: the card renders the image inside a
      // maxHeight box, and raising this past a screenful would push the khata
      // off the top of the exported PNG.
      expect(kShareAttachmentMaxHeight, lessThanOrEqualTo(400));
    });
  });

  group('the export preview composer', () {
    Future<void> openWholeListPreview(
      WidgetTester tester,
      AppState state,
    ) async {
      await openExportSheet(tester, state);
      await tester.tap(find.text('Image of the whole list'));
      await tester.pumpAndSettle();
    }

    testWidgets('it offers a message field and an image button', (
      tester,
    ) async {
      final state = await _stateWithFriends();
      await openWholeListPreview(tester, state);

      expect(find.text('Add a message (optional)'), findsOneWidget);
      expect(find.byTooltip('Add an image'), findsOneWidget);
      expect(find.text('Share image'), findsOneWidget);
    });

    testWidgets('typing a message puts it on the card as you go', (
      tester,
    ) async {
      final state = await _stateWithFriends();
      await openWholeListPreview(tester, state);

      // Scoped to the card, since the composer field holds the same string.
      // The card is what gets captured, so finding it here is finding it in
      // the exported PNG.
      Finder onCard(String text) => find.descendant(
        of: find.byType(LedgerShareCard),
        matching: find.text(text),
      );

      expect(onCard('Bhai, settle up when you can'), findsNothing);

      await tester.enterText(
        find.byType(TextField),
        'Bhai, settle up when you can',
      );
      await tester.pumpAndSettle();

      expect(onCard('Bhai, settle up when you can'), findsOneWidget);
    });

    testWidgets('clearing the message takes it back off', (tester) async {
      final state = await _stateWithFriends();
      await openWholeListPreview(tester, state);

      Finder onCard(String text) => find.descendant(
        of: find.byType(LedgerShareCard),
        matching: find.text(text),
      );

      await tester.enterText(find.byType(TextField), 'Pay up');
      await tester.pumpAndSettle();
      expect(onCard('Pay up'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(onCard('Pay up'), findsNothing);
    });

    testWidgets('a single friend page gets the same composer', (tester) async {
      final state = await _stateWithFriends();
      await tester.pumpWidget(HisabhApp(state: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.groups_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sandip').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Export as image'));
      await tester.pumpAndSettle();

      expect(find.text('Add a message for Sandip (optional)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Scan this QR');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(FriendShareCard),
          matching: find.text('Scan this QR'),
        ),
        findsOneWidget,
      );
    });
  });

  group('ShareExtras', () {
    test('it knows when it has something worth drawing', () {
      expect(const ShareExtras().isEmpty, isTrue);
      expect(const ShareExtras(note: 'hi').hasNote, isTrue);
      expect(const ShareExtras(note: '  ').hasNote, isFalse);
      expect(ShareExtras(image: _png).hasImage, isTrue);
    });

    test('the note is trimmed before it is drawn or sent', () {
      expect(const ShareExtras(note: '  pay me  ').trimmedNote, 'pay me');
    });

    test('an image can be cleared without touching the note', () {
      final withBoth = ShareExtras(note: 'hi', image: _png);
      final cleared = withBoth.copyWith(clearImage: true);

      expect(cleared.hasImage, isFalse);
      expect(cleared.note, 'hi');
    });
  });
}
