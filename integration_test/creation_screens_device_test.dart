import 'package:app_smarana/features/notes/models/note_workspace_models.dart';
import 'package:app_smarana/features/notes/notes_screen.dart';
import 'package:app_smarana/features/reminders/screens/add_reminder_screen.dart';
import 'package:app_smarana/features/reminders/services/reminder_storage.dart';
import 'package:app_smarana/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder _findPlainText(String text) {
  return find.byWidgetPredicate((widget) {
    if (widget is RichText) return widget.text.toPlainText() == text;
    if (widget is Text) return widget.data == text;
    return false;
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final dark in [false, true]) {
    final modeLabel = dark ? 'dark' : 'light';

    testWidgets('reminder title placeholder clears on typing ($modeLabel)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? buildDarkTheme() : buildLightTheme(),
          home: AddReminderScreen(storage: ReminderStorage()),
        ),
      );
      await tester.pumpAndSettle();

      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey('title-field')),
      );
      expect(titleField.controller?.text, '');
      expect(titleField.decoration?.hintText, 'What needs your attention?');
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byKey(const ValueKey('title-field')),
        'Dentist appointment',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('title-field')))
            .controller!
            .text,
        'Dentist appointment',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('note placeholders show, clear on typing, and save ($modeLabel)', (
      tester,
    ) async {
      final notebook = Notebook(
        id: 'device-book-$modeLabel',
        name: 'Quick Ideas',
        iconType: NotebookIconType.ideas,
        notes: const [],
        createdAt: DateTime(2026, 10, 1),
        updatedAt: DateTime(2026, 10, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? buildDarkTheme() : buildLightTheme(),
          home: NotesScreen(initialNotebooks: [notebook]),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('notes-add-note-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notes-quick-create-text')));
      await tester.pumpAndSettle();

      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey('rich-note-title-field')),
      );
      expect(titleField.decoration?.hintText, 'Give this note a title');
      expect(_findPlainText('Capture your thoughts...'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final noteTitle = 'Device note $modeLabel';
      await tester.enterText(
        find.byKey(const ValueKey('rich-note-title-field')),
        noteTitle,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('note-editor-back')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(noteTitle), findsOneWidget);

      await tester.tap(find.text(noteTitle));
      await tester.pumpAndSettle();
      expect(find.text(noteTitle), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
