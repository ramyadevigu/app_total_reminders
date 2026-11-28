import 'package:timezone/timezone.dart' as timezone;

import '../../reminders/models/reminder.dart';
import 'calendar_service.dart';

class CalendarAllDaySpan {
  const CalendarAllDaySpan({
    required this.reminder,
    required this.startDate,
    required this.endDateExclusive,
  });

  final Reminder reminder;
  final DateTime startDate;
  final DateTime endDateExclusive;
}

class CalendarTimedSegment {
  const CalendarTimedSegment({
    required this.occurrence,
    required this.startMinute,
    required this.durationMinutes,
    this.lane = 0,
    this.laneCount = 1,
  });

  final CalendarOccurrence occurrence;
  final int startMinute;
  final int durationMinutes;
  final int lane;
  final int laneCount;

  CalendarTimedSegment copyWith({int? lane, int? laneCount}) {
    return CalendarTimedSegment(
      occurrence: occurrence,
      startMinute: startMinute,
      durationMinutes: durationMinutes,
      lane: lane ?? this.lane,
      laneCount: laneCount ?? this.laneCount,
    );
  }
}

class CalendarOverlapLayout {
  const CalendarOverlapLayout({
    required this.segments,
    required this.laneCount,
  });

  final List<CalendarTimedSegment> segments;
  final int laneCount;
}

class CalendarEngine {
  const CalendarEngine();

  DateTime dateOnly(DateTime dateTime) {
    final local = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return DateTime(local.year, local.month, local.day);
  }

  List<CalendarAllDaySpan> allDaySpans(
    Iterable<CalendarOccurrence> occurrences,
  ) {
    final spans = <CalendarAllDaySpan>[];
    for (final occurrence in occurrences) {
      final reminder = occurrence.reminder;
      if (!reminder.isAllDay) {
        continue;
      }

      final start = dateOnly(occurrence.dateTime);
      var end = reminder.allDayEndDate == null
          ? start.add(const Duration(days: 1))
          : dateOnly(reminder.allDayEndDate!);
      if (!end.isAfter(start)) {
        end = start.add(const Duration(days: 1));
      }
      spans.add(
        CalendarAllDaySpan(
          reminder: reminder,
          startDate: start,
          endDateExclusive: end,
        ),
      );
    }
    return List.unmodifiable(spans);
  }

  CalendarOverlapLayout overlapLayout(
    Iterable<CalendarOccurrence> occurrences,
  ) {
    final timed = <CalendarTimedSegment>[];
    for (final occurrence in occurrences) {
      final reminder = occurrence.reminder;
      if (reminder.isAllDay) {
        continue;
      }
      final local = occurrence.dateTime.isUtc
          ? occurrence.dateTime.toLocal()
          : occurrence.dateTime;
      final duration = reminder.durationMinutes.clamp(1, 1440).toInt();
      timed.add(
        CalendarTimedSegment(
          occurrence: occurrence,
          startMinute: local.hour * 60 + local.minute,
          durationMinutes: duration,
        ),
      );
    }

    timed.sort((first, second) {
      final start = first.startMinute.compareTo(second.startMinute);
      if (start != 0) {
        return start;
      }
      return first.occurrence.reminder.title.compareTo(
        second.occurrence.reminder.title,
      );
    });

    final laneEnds = <int>[];
    final assigned = <CalendarTimedSegment>[];
    for (final segment in timed) {
      var lane = laneEnds.indexWhere((end) => end <= segment.startMinute);
      if (lane == -1) {
        lane = laneEnds.length;
        laneEnds.add(segment.startMinute + segment.durationMinutes);
      } else {
        laneEnds[lane] = segment.startMinute + segment.durationMinutes;
      }
      assigned.add(segment.copyWith(lane: lane));
    }

    var laneCount = laneEnds.isEmpty ? 1 : laneEnds.length;
    laneCount = laneCount < 1 ? 1 : laneCount;
    final laidOut = assigned
        .map((segment) => segment.copyWith(laneCount: laneCount))
        .toList();
    laidOut.sort((first, second) {
      final start = first.startMinute.compareTo(second.startMinute);
      if (start != 0) {
        return start;
      }
      return first.occurrence.reminder.title.compareTo(
        second.occurrence.reminder.title,
      );
    });
    return CalendarOverlapLayout(
      segments: List.unmodifiable(laidOut),
      laneCount: laneCount,
    );
  }

  DateTime convertToTimeZone(DateTime dateTime, String? timeZoneId) {
    if (timeZoneId == null || timeZoneId.trim().isEmpty) {
      return dateTime;
    }
    try {
      final location = timezone.getLocation(timeZoneId);
      return timezone.TZDateTime.from(dateTime, location);
    } on Object {
      return dateTime;
    }
  }

  int currentTimeMinute(DateTime now, {String? timeZoneId}) {
    final converted = convertToTimeZone(now, timeZoneId);
    return converted.hour * 60 + converted.minute;
  }
}
