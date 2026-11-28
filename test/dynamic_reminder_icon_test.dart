import 'dart:io';

import 'package:app_smarana/widgets/dynamic_reminder_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('formats local date parts and local next midnight', () {
    expect(
      DynamicReminderIconDateParts.from(DateTime(2026, 3, 3)).dayText,
      '03',
    );
    expect(
      dynamicReminderIconTextColor(Brightness.light),
      const Color(0xFF202020),
    );
    expect(
      dynamicReminderIconTextColor(Brightness.dark),
      const Color(0xFFF2F2F2),
    );

    expect(
      DynamicReminderIconDateParts.from(DateTime(2026, 1, 1)),
      const DynamicReminderIconDateParts(
        day: 1,
        monthAbbreviation: 'JAN',
        monthName: 'January',
      ),
    );
    expect(
      DynamicReminderIconDateParts.from(DateTime(2026, 11, 28)),
      const DynamicReminderIconDateParts(
        day: 28,
        monthAbbreviation: 'NOV',
        monthName: 'November',
      ),
    );
    expect(
      DynamicReminderIconDateParts.from(DateTime(2026, 12, 31)),
      const DynamicReminderIconDateParts(
        day: 31,
        monthAbbreviation: 'DEC',
        monthName: 'December',
      ),
    );

    const monthAbbreviations = <String>[
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    for (var month = 1; month <= 12; month++) {
      expect(
        DynamicReminderIconDateParts.from(DateTime(2026, month, 15))
            .monthAbbreviation,
        monthAbbreviations[month - 1],
      );
    }

    expect(
      durationUntilLocalMidnight(DateTime(2026, 11, 28, 23, 59, 58)),
      const Duration(seconds: 2),
    );
  });

  test('approved PNG assets match the asset bundle bytes', () async {
    final lightFile = File('assets/images/Light Background.png')
        .readAsBytesSync();
    final darkFile = File('assets/images/Dark Background.png')
        .readAsBytesSync();
    final lightBundle = await rootBundle.load(
      'assets/images/Light Background.png',
    );
    final darkBundle = await rootBundle.load(
      'assets/images/Dark Background.png',
    );

    expect(lightBundle.buffer.asUint8List(), orderedEquals(lightFile));
    expect(darkBundle.buffer.asUint8List(), orderedEquals(darkFile));
  });

  testWidgets('renders 28/NOV with the light PNG and semantic label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: Scaffold(
          body: DynamicReminderIcon(
            size: 128,
            clock: () => DateTime(2026, 11, 28),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Calendar, 28 November'), findsOneWidget);

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as AssetImage;
    expect(provider.assetName, 'assets/images/Light Background.png');
  });

  testWidgets('renders the dark PNG in dark mode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          body: DynamicReminderIcon(clock: () => DateTime(2026, 12, 31)),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Calendar, 31 December'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as AssetImage;
    expect(provider.assetName, 'assets/images/Dark Background.png');
  });

  testWidgets('updates at local midnight', (tester) async {
    var now = DateTime(2026, 11, 28, 23, 59, 58);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: Scaffold(body: DynamicReminderIcon(clock: () => now)),
      ),
    );
    expect(find.bySemanticsLabel('Calendar, 28 November'), findsOneWidget);

    now = DateTime(2026, 11, 29, 0, 0, 0);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(find.bySemanticsLabel('Calendar, 29 November'), findsOneWidget);
  });

  testWidgets('refreshes on app resume', (tester) async {
    var now = DateTime(2026, 12, 31, 22);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(body: DynamicReminderIcon(clock: () => now)),
      ),
    );

    now = DateTime(2027, 1, 1, 9);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.bySemanticsLabel('Calendar, 1 January'), findsOneWidget);
  });

  testWidgets('preserves 539/464 aspect ratio and clamps undersized input', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DynamicReminderIcon(
            size: 64,
            clock: () => DateTime(2026, 11, 28),
          ),
        ),
      ),
    );

    final icon = tester.widget<SizedBox>(
      find
          .descendant(
            of: find.bySemanticsLabel('Calendar, 28 November'),
            matching: find.byType(SizedBox),
          )
          .first,
    );
    expect(icon.width, dynamicReminderIconMinimumSize);
    expect(
      icon.height,
      closeTo(
        128 * dynamicReminderIconSourceHeight / dynamicReminderIconSourceWidth,
        0.001,
      ),
    );
  });

  testWidgets('updates platform brightness PNG selection', (tester) async {
    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.light;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        darkTheme: ThemeData(brightness: Brightness.dark),
        themeMode: ThemeMode.system,
        home: Scaffold(
          body: DynamicReminderIcon(clock: () => DateTime(2026, 11, 28)),
        ),
      ),
    );

    var image = tester.widget<Image>(find.byType(Image));
    var provider = image.image as AssetImage;
    expect(provider.assetName, 'assets/images/Light Background.png');

    tester.binding.platformDispatcher.platformBrightnessTestValue =
        Brightness.dark;
    await tester.pumpAndSettle();

    image = tester.widget<Image>(find.byType(Image));
    provider = image.image as AssetImage;
    expect(provider.assetName, 'assets/images/Dark Background.png');
  });

  testWidgets('golden 128dp light 28/NOV', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: Scaffold(
          backgroundColor: Colors.white,
          body: RepaintBoundary(
            child: DynamicReminderIcon(
              size: 128,
              clock: () => DateTime(2026, 11, 28),
            ),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(DynamicReminderIcon),
      matchesGoldenFile('goldens/dynamic_reminder_icon_light_128_28_NOV.png'),
    );
  });

  testWidgets('golden 128dp dark 31/DEC', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          backgroundColor: const Color(0xFF202020),
          body: RepaintBoundary(
            child: DynamicReminderIcon(
              size: 128,
              clock: () => DateTime(2026, 12, 31),
            ),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(DynamicReminderIcon),
      matchesGoldenFile('goldens/dynamic_reminder_icon_dark_128_31_DEC.png'),
    );
  });
}
