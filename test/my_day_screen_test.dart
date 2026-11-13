import 'dart:convert';

import 'package:app_smarana/features/my_day/models/my_day_task.dart';
import 'package:app_smarana/features/my_day/my_day_screen.dart';
import 'package:app_smarana/features/my_day/services/my_day_task_storage.dart';
import 'package:app_smarana/features/my_day/widgets/circular_task_checkbox.dart';
import 'package:app_smarana/features/notes/models/note_workspace_models.dart';
import 'package:app_smarana/features/notes/services/note_workspace_storage.dart';
import 'package:app_smarana/features/reminders/models/reminder.dart';
import 'package:app_smarana/features/reminders/services/reminder_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_reminder_notification_scheduler.dart';

bool _checkboxValue(WidgetTester tester) =>
    tester.widget<CircularTaskCheckbox>(find.byType(CircularTaskCheckbox)).value;

void main() {
  test('MyDayTask round-trips notes and checklist through JSON', () {
    final task = MyDayTask(
      id: 'task-1',
      title: 'Plan trip',
      createdAt: DateTime(2026, 10, 8),
      notes: 'Pack light',
      checklist: const [
        MyDayChecklistItem(id: 'c1', title: 'Passport', completed: true),
        MyDayChecklistItem(id: 'c2', title: 'Charger', completed: false),
      ],
    );

    final decoded = MyDayTask.fromJson(
      jsonDecode(jsonEncode(task.toJson())) as Map<String, dynamic>,
    );

    expect(decoded.notes, 'Pack light');
    expect(decoded.checklist.length, 2);
    expect(decoded.checklist.first.title, 'Passport');
    expect(decoded.checklist.first.completed, isTrue);
    expect(decoded.checklist.last.completed, isFalse);
  });

  Future<void> pumpMyDay(WidgetTester tester, ReminderStorage storage) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MyDayScreen(
          appMenu: const SizedBox.shrink(),
          navigationDrawer: const SizedBox.shrink(),
          storage: storage,
          clock: () => DateTime(2026, 10, 8, 8),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('add a task opens an inline focused composer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await pumpMyDay(tester, storage);

    await tester.tap(find.byKey(const ValueKey('my-day-add-task')));
    await tester.pumpAndSettle();

    final input = tester.widget<TextField>(
      find.byKey(const ValueKey('my-day-task-input')),
    );
    expect(input.decoration?.hintText, 'Enter a task');
    expect(input.focusNode?.hasFocus, isTrue);
    expect(find.byKey(const ValueKey('my-day-add-task')), findsNothing);
  });

  testWidgets('Enter saves an inline task without creating a reminder', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await pumpMyDay(tester, storage);

    await tester.tap(find.byKey(const ValueKey('my-day-add-task')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('my-day-task-input')),
      'Plan the week',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Plan the week'), findsOneWidget);
    expect(await storage.getReminders(), isEmpty);
    final saved = await MyDayTaskStorage().loadTasks();
    expect(saved.single.title, 'Plan the week');
    expect(saved.single.isCompleted, isFalse);
  });

  testWidgets('Escape cancels the inline composer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await pumpMyDay(tester, storage);

    await tester.tap(find.byKey(const ValueKey('my-day-add-task')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('my-day-task-input')), findsNothing);
    expect(find.byKey(const ValueKey('my-day-add-task')), findsOneWidget);
    expect(await MyDayTaskStorage().loadTasks(), isEmpty);
  });

  testWidgets('a completed my-day task can be marked incomplete', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await MyDayTaskStorage().saveTasks([
      MyDayTask(
        id: 'done-task',
        title: 'Water plants',
        createdAt: DateTime(2026, 10, 8, 6),
        completedAt: DateTime(2026, 10, 8, 7),
      ),
    ]);
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await pumpMyDay(tester, storage);

    await tester.tap(find.text('Completed (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CircularTaskCheckbox));
    await tester.pumpAndSettle();

    expect(
      tester.widget<CircularTaskCheckbox>(find.byType(CircularTaskCheckbox)).value,
      isFalse,
    );
    expect((await MyDayTaskStorage().loadTasks()).single.isCompleted, isFalse);
  });

  testWidgets('completes and persists a daily task occurrence', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await storage.addReminder(
      Reminder(
        id: 'daily-task',
        title: 'Review plans',
        dateTime: DateTime(2026, 10, 7, 9),
        recurrenceRule: const RecurrenceRule(type: RecurrenceType.daily),
        createdAt: DateTime(2026, 10, 1),
      ),
    );
    final screen = MyDayScreen(
      appMenu: const SizedBox.shrink(),
      navigationDrawer: const SizedBox.shrink(),
      storage: storage,
      clock: () => DateTime(2026, 10, 8, 8),
    );

    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
    expect(find.text('Review plans'), findsOneWidget);
    expect(_checkboxValue(tester), isFalse);

    await tester.tap(find.byType(CircularTaskCheckbox));
    await tester.pumpAndSettle();
    expect(_checkboxValue(tester), isTrue);
    expect((await storage.getReminders()).single.isCompleted, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
    expect(find.text('Completed (1)'), findsOneWidget);
    await tester.tap(find.text('Completed (1)'));
    await tester.pumpAndSettle();
    expect(_checkboxValue(tester), isTrue);
  });

  testWidgets('in-progress status survives switching to Board view', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'my_day_in_progress_v1': jsonEncode(['2026-10-8:board-task']),
    });
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await storage.addReminder(
      Reminder(
        id: 'board-task',
        title: 'Write report',
        dateTime: DateTime(2026, 10, 8, 10),
        createdAt: DateTime(2026, 10, 1),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MyDayScreen(
          appMenu: const SizedBox.shrink(),
          navigationDrawer: const SizedBox.shrink(),
          storage: storage,
          clock: () => DateTime(2026, 10, 8, 8),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('In progress'), findsOneWidget);

    await tester.tap(find.text('Board'));
    await tester.pumpAndSettle();
    expect(find.text('Write report'), findsOneWidget);
    expect(find.text('In progress'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completing a one-time reminder cancels its notification', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final scheduler = FakeReminderNotificationScheduler();
    final storage = ReminderStorage(notificationScheduler: scheduler);
    await storage.addReminder(
      Reminder(
        id: 'one-time-task',
        title: 'Send the proposal',
        dateTime: DateTime(2026, 10, 8, 14),
        createdAt: DateTime(2026, 10, 1),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MyDayScreen(
          appMenu: const SizedBox.shrink(),
          navigationDrawer: const SizedBox.shrink(),
          storage: storage,
          clock: () => DateTime(2026, 10, 8, 8),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(CircularTaskCheckbox));
    await tester.pumpAndSettle();

    expect((await storage.getReminders()).single.isCompleted, isTrue);
    expect(scheduler.operations.last, 'cancel:one-time-task');
    expect(_checkboxValue(tester), isTrue);
  });

  testWidgets('overdue reminders can be carried to today', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await storage.addReminder(
      Reminder(
        id: 'overdue-task',
        title: 'Finish the draft',
        dateTime: DateTime(2026, 10, 7, 15),
        createdAt: DateTime(2026, 10, 1),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MyDayScreen(
          appMenu: const SizedBox.shrink(),
          navigationDrawer: const SizedBox.shrink(),
          storage: storage,
          clock: () => DateTime(2026, 10, 8, 8),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Overdue'), findsOneWidget);
    await tester.tap(find.byTooltip('Task options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to today'));
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsOneWidget);
    expect((await storage.getReminders()).single.dateTime.day, 8);
  });

  testWidgets('task reordering is persisted for the current day', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    for (final reminder in [
      Reminder(
        id: 'first-task',
        title: 'First task',
        dateTime: DateTime(2026, 10, 8, 9),
        createdAt: DateTime(2026, 10, 1),
      ),
      Reminder(
        id: 'second-task',
        title: 'Second task',
        dateTime: DateTime(2026, 10, 8, 10),
        createdAt: DateTime(2026, 10, 1),
      ),
    ]) {
      await storage.addReminder(reminder);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: MyDayScreen(
          appMenu: const SizedBox.shrink(),
          navigationDrawer: const SizedBox.shrink(),
          storage: storage,
          clock: () => DateTime(2026, 10, 8, 8),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.timedDrag(
      find.byIcon(Icons.drag_handle_rounded).at(1),
      const Offset(0, -100),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();

    final rawOrder = (await SharedPreferences.getInstance()).getString(
      'my_day_task_order_v1',
    );
    expect(rawOrder, isNotNull);
    final order = (jsonDecode(rawOrder!) as Map<String, dynamic>)['2026-10-8'];
    expect(order, ['second-task', 'first-task']);
  });

  testWidgets('note-linked reminders show their source and open the note', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 10, 8);
    final workspaceStorage = NoteWorkspaceStorage();
    await workspaceStorage.saveWorkspace([
      Notebook(
        id: 'work-notebook',
        name: 'Work',
        iconType: NotebookIconType.work,
        notes: [
          NoteEntry(
            id: 'presentation-note',
            notebookId: 'work-notebook',
            title: 'Presentation',
            content: 'Prepare slides',
            createdAt: now,
            updatedAt: now,
            reminderId: 'presentation-reminder',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    ]);
    final storage = ReminderStorage(
      notificationScheduler: FakeReminderNotificationScheduler(),
    );
    await storage.addReminder(
      Reminder(
        id: 'presentation-reminder',
        title: 'Prepare presentation',
        dateTime: DateTime(2026, 10, 8, 18),
        createdAt: now,
      ),
    );
    String? openedNotebookId;
    NoteEntry? openedNote;

    await tester.pumpWidget(
      MaterialApp(
        home: MyDayScreen(
          appMenu: const SizedBox.shrink(),
          navigationDrawer: const SizedBox.shrink(),
          storage: storage,
          workspaceStorage: workspaceStorage,
          clock: () => DateTime(2026, 10, 8, 8),
          onNoteSelected: (notebookId, note) {
            openedNotebookId = notebookId;
            openedNote = note;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notes · Work'), findsOneWidget);
    await tester.tap(find.text('Notes · Work'));
    expect(openedNotebookId, 'work-notebook');
    expect(openedNote?.id, 'presentation-note');
  });
}
