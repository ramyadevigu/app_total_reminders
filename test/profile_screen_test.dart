import 'package:app_smarana/features/auth/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('local profile supports name and mobile editing', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const MaterialApp(
        home: ProfileScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Account Settings'), findsOneWidget);
    expect(find.text('Local profile'), findsWidgets);
    expect(find.text('Personal information'), findsOneWidget);
    expect(find.text('Google account'), findsOneWidget);
    expect(find.text('Not connected'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edit-profile-name-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Local User');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Local User'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('edit-mobile-number-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '+91 98765 43210');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('+91 98765 43210'), findsOneWidget);
  });
}
