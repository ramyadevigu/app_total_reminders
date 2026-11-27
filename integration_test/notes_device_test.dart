import 'package:app_smarana/features/notes/models/note_workspace_models.dart';
import 'package:app_smarana/features/notes/notes_screen.dart';
import 'package:app_smarana/features/notes/widgets/recent_note_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('plus button creates a text note that persists on the Notes page', (
    tester,
  ) async {
    final notebook = Notebook(
      id: 'device-book',
      name: 'Quick Ideas',
      iconType: NotebookIconType.ideas,
      notes: const [],
      createdAt: DateTime(2026, 10, 1),
      updatedAt: DateTime(2026, 10, 1),
    );

    await tester.pumpWidget(
      MaterialApp(home: NotesScreen(initialNotebooks: [notebook])),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('notes-add-note-fab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notes-quick-create-text')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('rich-note-title-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('rich-note-title-field')),
      'Device note',
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('note-editor-back')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Device note'), findsOneWidget);
    expect(find.byType(RecentNoteCard), findsOneWidget);

    await tester.tap(find.text('Device note'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rich-note-title-field')), findsOneWidget);
    expect(find.text('Device note'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
