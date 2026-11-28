import 'package:flutter/material.dart';

import '../../reminders/models/reminder.dart';
import '../services/calendar_engine.dart';
import '../services/calendar_service.dart';
import '../theme/calendar_colors.dart';

class CalendarTimelineGrid extends StatefulWidget {
  const CalendarTimelineGrid({
    required this.dates,
    required this.occurrencesFor,
    required this.onReminderTap,
    this.clock = DateTime.now,
    this.hourHeight = 60,
    this.timeAxisWidth = 48,
    this.columnKeys,
    this.eventKeyPrefix = 'calendar-timeline-event',
    super.key,
  });

  final List<DateTime> dates;
  final List<CalendarOccurrence> Function(DateTime date) occurrencesFor;
  final ValueChanged<Reminder> onReminderTap;
  final DateTime Function() clock;
  final double hourHeight;
  final double timeAxisWidth;
  final List<Key>? columnKeys;
  final String eventKeyPrefix;

  @override
  State<CalendarTimelineGrid> createState() => _CalendarTimelineGridState();
}

class _CalendarTimelineGridState extends State<CalendarTimelineGrid> {
  static const CalendarEngine _engine = CalendarEngine();
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    final now = widget.clock();
    final timelineHeight = 24 * widget.hourHeight;
    final initialOffset = ((now.hour - 2) * widget.hourHeight).clamp(
      0,
      (timelineHeight - 360).clamp(0, timelineHeight),
    );
    _scrollController = ScrollController(
      initialScrollOffset: initialOffset.toDouble(),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final now = widget.clock();
    final columnCount = widget.dates.length;
    final timelineHeight = 24 * widget.hourHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildAllDayBand(context, columnCount),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey('calendar-timeline-scroll'),
            controller: _scrollController,
            padding: const EdgeInsets.only(bottom: 100),
            child: SizedBox(
              height: timelineHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final contentWidth =
                      (constraints.maxWidth - widget.timeAxisWidth).clamp(
                        0,
                        constraints.maxWidth,
                      );
                  final columnWidth = contentWidth / columnCount;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var hour = 0; hour < 24; hour++) ...[
                        Positioned(
                          key: ValueKey('calendar-timeline-hour-$hour'),
                          top: hour * widget.hourHeight,
                          left: 0,
                          right: 0,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: widget.timeAxisWidth,
                                child: Text(
                                  localizations.formatTimeOfDay(
                                    TimeOfDay(hour: hour, minute: 0),
                                    alwaysUse24HourFormat: true,
                                  ),
                                  textAlign: TextAlign.right,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (hour < 23)
                          Positioned(
                            top: (hour + 0.5) * widget.hourHeight,
                            left: widget.timeAxisWidth,
                            right: 0,
                            child: Container(
                              height: 1,
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                        if (hour < 24)
                          for (final quarter in [0.25, 0.75])
                            Positioned(
                              top: (hour + quarter) * widget.hourHeight,
                              left: widget.timeAxisWidth,
                              right: 0,
                              child: Container(
                                height: 1,
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.14),
                              ),
                            ),
                      ],
                      for (var column = 0; column < columnCount; column++)
                        Positioned(
                          top: 0,
                          bottom: 0,
                          left: widget.timeAxisWidth + column * columnWidth,
                          width: 1,
                          child: Container(
                            color: theme.colorScheme.outlineVariant.withValues(
                              alpha: 0.45,
                            ),
                          ),
                        ),
                      for (var column = 0; column < columnCount; column++)
                        ..._buildTimedEvents(
                          context,
                          date: widget.dates[column],
                          column: column,
                          columnWidth: columnWidth,
                        ),
                      if (widget.dates.any((date) => _sameDay(date, now)))
                        ..._buildCurrentTimeMarkers(
                          context,
                          now: now,
                          columnWidth: columnWidth,
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAllDayBand(BuildContext context, int columnCount) {
    final theme = Theme.of(context);
    final allDayByColumn = [
      for (final date in widget.dates) _allDayOccurrencesForDate(date),
    ];
    final hasAllDay = allDayByColumn.any((items) => items.isNotEmpty);
    if (!hasAllDay) {
      return const SizedBox.shrink();
    }

    return Container(
      key: const ValueKey('calendar-timeline-all-day-band'),
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: widget.timeAxisWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: 10, right: 6),
              child: Text(
                'All-day',
                textAlign: TextAlign.right,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (var column = 0; column < columnCount; column++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 4, 2, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final occurrence in allDayByColumn[column])
                      _buildAllDayEvent(context, occurrence),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<CalendarOccurrence> _allDayOccurrencesForDate(DateTime date) {
    final starts = <CalendarOccurrence>{
      for (final rangeDate in widget.dates)
        ...widget
            .occurrencesFor(rangeDate)
            .where((occurrence) => occurrence.reminder.isAllDay),
    }.toList();
    final direct = widget
        .occurrencesFor(date)
        .where((occurrence) => occurrence.reminder.isAllDay)
        .toList();
    final spanned = <CalendarOccurrence>[];
    for (final start in starts) {
      final reminder = start.reminder;
      final end = reminder.allDayEndDate;
      if (end == null) {
        continue;
      }
      final startDate = _engine.dateOnly(start.dateTime);
      final endExclusive = _engine.dateOnly(end);
      final dateOnly = _engine.dateOnly(date);
      if (!dateOnly.isBefore(startDate) && dateOnly.isBefore(endExclusive)) {
        spanned.add(start);
      }
    }
    final result = <CalendarOccurrence>[...direct, ...spanned];
    final seen = <String>{};
    return [
      for (final occurrence in result)
        if (seen.add('${occurrence.reminder.id}-${_engine.dateOnly(date)}'))
          occurrence,
    ];
  }

  Widget _buildAllDayEvent(
    BuildContext context,
    CalendarOccurrence occurrence,
  ) {
    final theme = Theme.of(context);
    final reminder = occurrence.reminder;
    final colors = CalendarColors.forReminder(reminder.id);
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      key: ValueKey(
        'calendar-timeline-all-day-${reminder.id}-${occurrence.dateTime}',
      ),
      button: true,
      label: 'All-day, ${reminder.title}',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: colors.surface(dark),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: () => widget.onReminderTap(reminder),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
              child: Text(
                reminder.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.foreground(dark),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildTimedEvents(
    BuildContext context, {
    required DateTime date,
    required int column,
    required double columnWidth,
  }) {
    final occurrences = widget.occurrencesFor(date);
    final layout = _engine.overlapLayout(occurrences);
    final laneWidth = columnWidth / layout.laneCount;
    final key = widget.columnKeys != null && column < widget.columnKeys!.length
        ? widget.columnKeys![column]
        : null;
    return [
      Positioned(
        top: 0,
        bottom: 0,
        left: widget.timeAxisWidth + column * columnWidth,
        width: columnWidth,
        child: KeyedSubtree(
          key: key,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final segment in layout.segments)
                Positioned(
                  key: ValueKey(
                    '${widget.eventKeyPrefix}-'
                    '${segment.occurrence.reminder.id}-'
                    '${date.year}-${date.month}-${date.day}',
                  ),
                  top: segment.startMinute / 60 * widget.hourHeight,
                  left: segment.lane * laneWidth + 2,
                  width: (laneWidth - 4).clamp(28, columnWidth).toDouble(),
                  height: (segment.durationMinutes / 60 * widget.hourHeight)
                      .clamp(36, 24 * widget.hourHeight)
                      .toDouble(),
                  child: _buildTimedEvent(context, segment),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildTimedEvent(BuildContext context, CalendarTimedSegment segment) {
    final reminder = segment.occurrence.reminder;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = CalendarColors.forReminder(reminder.id);
    final localizations = MaterialLocalizations.of(context);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(segment.occurrence.dateTime),
      alwaysUse24HourFormat: true,
    );
    final isRecurring = reminder.recurrenceRule.type != RecurrenceType.none;
    final isAlarm =
        reminder.notificationMode ==
        ReminderNotificationMode.alarmAndNotification;

    return Semantics(
      button: true,
      label: [
        time,
        reminder.title,
        if (isRecurring) 'repeats',
        if (isAlarm) 'alarm',
      ].join(', '),
      child: Tooltip(
        message: '${reminder.title}, $time',
        child: Material(
          color: colors.surface(dark),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: () => widget.onReminderTap(reminder),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(color: colors.foreground(dark), width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.foreground(dark),
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    reminder.title,
                    maxLines: widget.dates.length == 1
                        ? 1
                        : widget.dates.length == 3
                        ? 3
                        : 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.foreground(dark),
                      fontSize: widget.dates.length == 7 ? 9 : 11,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                    ),
                  ),
                  if (isRecurring || isAlarm)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isRecurring)
                          Icon(
                            Icons.repeat,
                            size: 9,
                            color: colors.foreground(dark),
                          ),
                        if (isAlarm)
                          Icon(
                            Icons.alarm,
                            size: 9,
                            color: colors.foreground(dark),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildCurrentTimeMarkers(
    BuildContext context, {
    required DateTime now,
    required double columnWidth,
  }) {
    final theme = Theme.of(context);
    final minute = now.hour * 60 + now.minute;
    final top = minute / 60 * widget.hourHeight;
    final markers = <Widget>[];
    for (var column = 0; column < widget.dates.length; column++) {
      if (!_sameDay(widget.dates[column], now)) {
        continue;
      }
      markers.add(
        Positioned(
          key: const ValueKey('calendar-timeline-current-time'),
          top: top,
          left: widget.timeAxisWidth + column * columnWidth - 3,
          width: columnWidth + 3,
          height: 10,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.error,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Positioned(
                left: 5,
                right: 0,
                top: 3,
                child: Container(height: 2, color: theme.colorScheme.error),
              ),
            ],
          ),
        ),
      );
    }
    return markers;
  }
}
