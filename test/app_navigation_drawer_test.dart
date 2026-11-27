import 'package:app_smarana/app/app.dart';
import 'package:app_smarana/app/main_navigation.dart';
import 'package:app_smarana/features/notes/models/note_workspace_models.dart';
import 'package:app_smarana/features/notes/services/note_workspace_storage.dart';
import 'package:app_smarana/widgets/app_navigation_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CountingWorkspaceStorage extends NoteWorkspaceStorage {
  int loads = 0;

  @override
  Future<List<Notebook>> loadWorkspace() {
    loads++;
    return Future.value(const <Notebook>[]);
  }
}

void main() {
  testWidgets('four bottom tabs render and the drawer covers the shell height', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(MainNavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-my-day')), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-time')), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.byType(Drawer), findsOneWidget);
    expect(find.byKey(const ValueKey('navigation-myDay')), findsOneWidget);
    expect(
      tester.getSize(find.byType(Drawer)).height,
      greaterThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio - 1,
      ),
    );
  });

  testWidgets('selecting My Day opens its bottom-tab workspace', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-my-day')));
    await tester.pumpAndSettle();

    expect(find.text('My Day'), findsWidgets);
    expect(find.byType(MainNavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-calendar')), findsOneWidget);
    final navigationBar = tester.widget<MainNavigationBar>(
      find.byType(MainNavigationBar),
    );
    expect(navigationBar.selectedIndex, 1);
  });

  testWidgets('drawer header opens the local Account Settings profile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.text('Local profile'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('navigation-profile-header')),
      findsOneWidget,
    );
  });

  testWidgets('drawer reloads notebooks only when the workspace changes', (
    tester,
  ) async {
    final storage = _CountingWorkspaceStorage();
    final changes = ValueNotifier<int>(0);
    Widget drawer({Brightness brightness = Brightness.light}) => MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: AppNavigationDrawer(
          selectedDestination: AppNavigationDestination.calendar,
          onDestinationSelected: (_) {},
          onNotebookSelected: (_) {},
          onNoteSelected: (_, _) {},
          workspaceStorage: storage,
          workspaceChanges: changes,
        ),
      ),
    );

    await tester.pumpWidget(drawer());
    await tester.pumpAndSettle();
    expect(storage.loads, 1);

    await tester.pumpWidget(drawer(brightness: Brightness.dark));
    await tester.pumpAndSettle();
    expect(storage.loads, 1);

    changes.value++;
    await tester.pumpAndSettle();
    expect(storage.loads, 2);
  });
}
