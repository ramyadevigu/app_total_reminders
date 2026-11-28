import 'package:app_smarana/features/calender/services/calendar_engine.dart';
import 'package:app_smarana/features/calender/services/calendar_service.dart';
import 'package:app_smarana/features/reminders/models/reminder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as timezone_data;

void main() {
  const engine = CalendarEngine();

  setUpAll(timezone_data.initializeTimeZones);

  Reminder reminder({
    required String id,
    required DateTime dateTime,
    bool isAllDay = false,
    int durationMinutes = 60,
    DateTime? allDayEndDate,
  }) {
    return Reminder(
      id: id,
      title: id,
      dateTime: dateTime,
      createdAt: DateTime(2026, 9, 1),
      isAllDay: isAllDay,
      durationMinutes: durationMinutes,
      allDayEndDate: allDayEndDate,
    );
  }

  test('builds exclusive multi-day all-day spans', () {
    final allDay = reminder(
      id: 'trip',
      dateTime: DateTime(2026, 10, 3, 9),
      isAllDay: true,
      allDayEndDate: DateTime(2026, 10, 5),
    );

    final spans = engine.allDaySpans([
      CalendarOccurrence(reminder: allDay, dateTime: allDay.dateTime),
    ]);

    expect(spans, hasLength(1));
    expect(spans.single.startDate, DateTime(2026, 10, 3));
    expect(spans.single.endDateExclusive, DateTime(2026, 10, 5));
  });

  test('defaults a one-day all-day span to its exclusive next day', () {
    final allDay = reminder(
      id: 'holiday',
      dateTime: DateTime(2026, 10, 3),
      isAllDay: true,
    );

    final spans = engine.allDaySpans([
      CalendarOccurrence(reminder: allDay, dateTime: allDay.dateTime),
    ]);

    expect(spans.single.endDateExclusive, DateTime(2026, 10, 4));
  });

  test('assigns separate lanes and reuses a lane for adjacent events', () {
    final first = reminder(
      id: 'first',
      dateTime: DateTime(2026, 9, 28, 9),
      durationMinutes: 60,
    );
    final overlap = reminder(
      id: 'overlap',
      dateTime: DateTime(2026, 9, 28, 9, 30),
      durationMinutes: 60,
    );
    final adjacent = reminder(
      id: 'adjacent',
      dateTime: DateTime(2026, 9, 28, 10),
      durationMinutes: 30,
    );

    final layout = engine.overlapLayout([
      CalendarOccurrence(reminder: first, dateTime: first.dateTime),
      CalendarOccurrence(reminder: overlap, dateTime: overlap.dateTime),
      CalendarOccurrence(reminder: adjacent, dateTime: adjacent.dateTime),
    ]);

    expect(layout.laneCount, 2);
    expect(layout.segments[0].lane, 0);
    expect(layout.segments[1].lane, 1);
    expect(layout.segments[2].lane, 0);
  });

  test('assigns three lanes to three-way overlap', () {
    final occurrences = [9, 15, 30].map((minute) {
      final reminderValue = reminder(
        id: 'event-$minute',
        dateTime: DateTime(2026, 9, 28, 9, minute),
        durationMinutes: 60,
      );
      return CalendarOccurrence(
        reminder: reminderValue,
        dateTime: reminderValue.dateTime,
      );
    }).toList();

    final layout = engine.overlapLayout(occurrences);

    expect(layout.laneCount, 3);
    expect(layout.segments.map((segment) => segment.lane).toSet(), {0, 1, 2});
  });

  test('preserves event position and duration for timeline placement', () {
    final first = reminder(
      id: 'first',
      dateTime: DateTime(2026, 9, 28, 9, 15),
      durationMinutes: 90,
    );
    final second = reminder(
      id: 'second',
      dateTime: DateTime(2026, 9, 28, 10, 30),
      durationMinutes: 45,
    );

    final layout = engine.overlapLayout([
      CalendarOccurrence(reminder: first, dateTime: first.dateTime),
      CalendarOccurrence(reminder: second, dateTime: second.dateTime),
    ]);

    expect(layout.segments[0].startMinute, 9 * 60 + 15);
    expect(layout.segments[0].durationMinutes, 90);
    expect(layout.segments[1].startMinute, 10 * 60 + 30);
    expect(layout.segments[1].durationMinutes, 45);
  });

  test('keeps null timezone semantics without a local fallback', () {
    final utc = DateTime.utc(2026, 1, 15, 12, 30);

    expect(engine.convertToTimeZone(utc, null), utc);
    expect(engine.currentTimeMinute(utc), 12 * 60 + 30);
  });

  test('converts explicit timezone and handles US spring-forward', () {
    final utcBefore = DateTime.utc(2026, 3, 8, 6, 30);
    final utcAfter = DateTime.utc(2026, 3, 8, 7, 30);

    final before = engine.convertToTimeZone(utcBefore, 'America/New_York');
    final after = engine.convertToTimeZone(utcAfter, 'America/New_York');

    expect(before.hour, 1);
    expect(after.hour, 3);
  });

  test('returns an invalid timezone unchanged', () {
    final utc = DateTime.utc(2026, 9, 28, 9);

    expect(engine.convertToTimeZone(utc, 'Mars/Olympus_Mons'), utc);
  });
}
