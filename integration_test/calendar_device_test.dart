import 'dart:math';

import 'package:app_smarana/features/calender/calender_screen.dart';
import 'package:app_smarana/features/calender/models/calendar_view_mode.dart';
import 'package:app_smarana/features/reminders/models/reminder.dart';
import 'package:app_smarana/features/reminders/services/reminder_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/helpers/fake_reminder_notification_scheduler.dart';

Widget _app(ReminderStorage storage, CalendarViewMode mode) => MaterialApp(
  home: CalendarScreen(
    storage: storage,
    viewMode: mode,
    clock: () => DateTime(2026, 10, 8, 9),
    useInternalNavigationDrawer: false,
  ),
);

Future<ReminderStorage> _seededStorage() async {
  final storage = ReminderStorage(
    notificationScheduler: FakeReminderNotificationScheduler(),
  );
  final random = Random(7);
  for (var i = 0; i < 60; i++) {
    final day = 1 + random.nextInt(28);
    final recurring = i % 5 == 0;
    await storage.addReminder(
      Reminder(
        id: 'cal-$i',
        title: 'Calendar item $i',
        dateTime: DateTime(2026, 10, day, 6 + random.nextInt(14)),
        createdAt: DateTime(2026, 9, 1),
        recurrenceRule: recurring
            ? const RecurrenceRule(type: RecurrenceType.weekly, weekdays: [1, 3, 5])
            : const RecurrenceRule(type: RecurrenceType.none),
      ),
    );
  }
  return storage;
}

class _FrameStats {
  final List<FrameTiming> frames = [];

  void start() {
    frames.clear();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _onTimings(List<FrameTiming> timings) => frames.addAll(timings);

  void stop(String label) {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    if (frames.isEmpty) {
      debugPrint('CAL_PERF $label frames=0');
      return;
    }
    final totals = frames.map((f) => f.totalSpan.inMicroseconds / 1000).toList()
      ..sort();
    final builds = frames.map((f) => f.buildDuration.inMicroseconds / 1000).toList()
      ..sort();
    final rasters = frames.map((f) => f.rasterDuration.inMicroseconds / 1000).toList()
      ..sort();
    final janky = totals.where((t) => t > 16.7).length;
    double pct(List<double> v, double p) => v[((v.length - 1) * p).round()];
    debugPrint(
      'CAL_PERF $label frames=${frames.length} janky=$janky '
      'total_p50=${pct(totals, .5).toStringAsFixed(1)}ms '
      'total_p90=${pct(totals, .9).toStringAsFixed(1)}ms '
      'total_max=${totals.last.toStringAsFixed(1)}ms '
      'build_p90=${pct(builds, .9).toStringAsFixed(1)}ms '
      'raster_p90=${pct(rasters, .9).toStringAsFixed(1)}ms',
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  });

  testWidgets('calendar month, week and day swipes stay smooth on device', (
    tester,
  ) async {
    final storage = await _seededStorage();
    final stats = _FrameStats();

    await tester.pumpWidget(_app(storage, CalendarViewMode.month));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final monthRegion = find.byKey(const ValueKey('calendar-month-swipe-region'));
    stats.start();
    for (var i = 0; i < 6; i++) {
      await tester.fling(monthRegion, const Offset(-260, 0), 900);
      await tester.pumpAndSettle();
      await tester.fling(monthRegion, const Offset(260, 0), 900);
      await tester.pumpAndSettle();
    }
    stats.stop('month_swipe');
    expect(tester.takeException(), isNull);

    for (final mode in [CalendarViewMode.week, CalendarViewMode.day]) {
      await tester.pumpWidget(_app(storage, mode));
      await tester.pumpAndSettle();
      stats.start();
      for (var i = 0; i < 4; i++) {
        await tester.fling(
          find.byType(CalendarScreen),
          const Offset(-240, 0),
          900,
        );
        await tester.pumpAndSettle();
        await tester.fling(
          find.byType(CalendarScreen),
          const Offset(240, 0),
          900,
        );
        await tester.pumpAndSettle();
      }
      stats.stop('${mode.name}_swipe');
      expect(tester.takeException(), isNull);
    }
  });
}
