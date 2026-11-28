import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';

import 'models/calendar_view_mode.dart';
import 'widgets/calendar_view_selector.dart';
import '../reminders/models/reminder.dart';
import '../reminders/screens/add_reminder_screen.dart';
import '../reminders/services/reminder_storage.dart';
import 'services/calendar_service.dart';
import 'services/calendar_engine.dart';
import 'theme/calendar_colors.dart';
import '../../theme/app_design_tokens.dart';
import '../../theme/premium_surface.dart';
import '../../widgets/app_navigation_drawer.dart';

const _calendarMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _calendarShortMonthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sept',
  'Oct',
  'Nov',
  'Dec',
];

const _calendarShortWeekdayNames = [
  'Sun',
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
];

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    this.storage,
    this.clock = DateTime.now,
    this.viewMode = CalendarViewMode.month,
    this.onViewModeChanged,
    this.refreshRevision,
    this.appMenu,
    this.navigationDrawer,
    this.useInternalNavigationDrawer = true,
  });

  final ReminderStorage? storage;
  final DateTime Function() clock;
  final CalendarViewMode viewMode;
  final ValueChanged<CalendarViewMode>? onViewModeChanged;
  final ValueNotifier<int>? refreshRevision;
  final Widget? appMenu;
  final Widget? navigationDrawer;
  final bool useInternalNavigationDrawer;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with SingleTickerProviderStateMixin {
  late final ReminderStorage _storage;
  final CalendarService _calendarService = CalendarService();
  final CalendarEngine _calendarEngine = const CalendarEngine();

  late DateTime _selectedDate;
  late DateTime _displayedMonth;
  late DateTime _today;
  late CalendarViewMode _activeViewMode;
  List<Reminder> _reminders = [];
  Map<DateTime, List<CalendarOccurrence>> _occurrencesByDate = {};
  List<Reminder>? _visibleCacheReminders;
  DateTime? _visibleCacheStart;
  DateTime? _visibleCacheEnd;
  Map<DateTime, List<CalendarOccurrence>>? _visibleCacheOccurrences;
  List<CalendarOccurrence> _upcomingOccurrences = [];
  int _monthTransitionDirection = 1;
  static final SpringDescription _monthSettleSpring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 500, ratio: 1);
  late final AnimationController _monthSettleController;
  Animation<Offset>? _monthSettleAnimation;
  Offset _monthDragOffset = Offset.zero;
  final ValueNotifier<Offset> _monthDragNotifier = ValueNotifier(Offset.zero);
  Offset _monthGestureDelta = Offset.zero;
  Offset? _monthPointerPosition;
  int? _monthPointerId;
  VelocityTracker? _monthVelocityTracker;
  Axis? _monthDragAxis;
  int? _pendingMonthChange;
  double _weekSwipeDelta = 0;
  bool _isMonthTransitioning = false;
  bool _skipNextMonthSwitcherTransition = false;
  bool _isMonthPickerOpen = false;
  bool _isLoading = true;
  bool _hasLoadError = false;
  ValueNotifier<int>? _refreshRevision;
  VoidCallback? _refreshRevisionListener;

  @override
  void initState() {
    super.initState();
    _storage = widget.storage ?? ReminderStorage();
    final today = _dateOnly(widget.clock());
    _today = today;
    _activeViewMode = widget.viewMode;
    _selectedDate = today;
    _displayedMonth = DateTime(today.year, today.month);
    _monthSettleController = AnimationController.unbounded(vsync: this);
    _refreshRevision = widget.refreshRevision;
    _refreshRevisionListener = () {
      if (mounted) {
        _loadReminders();
      }
    };
    _refreshRevision?.addListener(_refreshRevisionListener!);
    _loadReminders();
  }

  @override
  void dispose() {
    _refreshRevision?.removeListener(_refreshRevisionListener!);
    _monthSettleController.dispose();
    _monthDragNotifier.dispose();
    super.dispose();
  }

  void _setMonthDragOffset(Offset offset) {
    _monthDragOffset = offset;
    _monthDragNotifier.value = offset;
  }

  void _completeMonthSettle() {
    if (!mounted) {
      return;
    }
    final monthChange = _pendingMonthChange;
    setState(() {
      if (monthChange != null) {
        _skipNextMonthSwitcherTransition = true;
        _applyMonthChange(monthChange);
      }
      _setMonthDragOffset(Offset.zero);
      _monthSettleAnimation = null;
      _isMonthTransitioning = false;
    });
    if (monthChange != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _skipNextMonthSwitcherTransition = false);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshRevision != widget.refreshRevision) {
      oldWidget.refreshRevision?.removeListener(_refreshRevisionListener!);
      _refreshRevision = widget.refreshRevision;
      _refreshRevisionListener = () {
        if (mounted) {
          _loadReminders();
        }
      };
      _refreshRevision?.addListener(_refreshRevisionListener!);
    }
    if (oldWidget.viewMode != widget.viewMode) {
      _activeViewMode = widget.viewMode;
      _isMonthPickerOpen = false;
      _refreshVisibleOccurrences();
    }
  }

  void _selectViewMode(CalendarViewMode mode) {
    if (_activeViewMode == mode) {
      return;
    }
    setState(() {
      _activeViewMode = mode;
      _isMonthPickerOpen = false;
      _refreshVisibleOccurrences();
      if (mode == CalendarViewMode.schedule) {
        _refreshUpcomingOccurrences();
      }
    });
    widget.onViewModeChanged?.call(mode);
  }

  Future<void> _loadReminders({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _hasLoadError = false;
      });
    }

    try {
      final reminders = await _storage.getReminders();
      if (!mounted) {
        return;
      }
      setState(() {
        _reminders = reminders;
        _hasLoadError = false;
        _isLoading = false;
        _refreshVisibleOccurrences();
        _refreshUpcomingOccurrences();
      });
    } on Exception {
      if (!mounted) {
        return;
      }
      setState(() {
        _hasLoadError = true;
        _isLoading = false;
      });
    }
  }

  void _refreshVisibleOccurrences() {
    final firstOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month);
    final leadingDays = firstOfMonth.weekday % DateTime.daysPerWeek;
    final firstGridDate = firstOfMonth.subtract(Duration(days: leadingDays));
    final monthEndExclusive = firstGridDate.add(
      Duration(days: _monthGridCellCount()),
    );
    final previewStart = _weekStart(_selectedDate)
        .subtract(const Duration(days: 7));
    final previewEndExclusive = previewStart.add(const Duration(days: 14));
    var start = previewStart.isBefore(firstGridDate)
        ? previewStart
        : firstGridDate;
    var endExclusive = previewEndExclusive.isAfter(monthEndExclusive)
        ? previewEndExclusive
        : monthEndExclusive;
    switch (_activeViewMode) {
      case CalendarViewMode.year:
        start = DateTime(_displayedMonth.year);
        endExclusive = DateTime(_displayedMonth.year + 1);
      case CalendarViewMode.week:
        start = _weekStart(_selectedDate);
        endExclusive = start.add(const Duration(days: 7));
      case CalendarViewMode.threeDay:
        start = _selectedDate.subtract(const Duration(days: 1));
        endExclusive = _selectedDate.add(const Duration(days: 2));
      case CalendarViewMode.day:
        start = _selectedDate;
        endExclusive = _selectedDate.add(const Duration(days: 1));
      case CalendarViewMode.schedule:
        start = DateTime(_displayedMonth.year, _displayedMonth.month);
        endExclusive = DateTime(
          _displayedMonth.year,
          _displayedMonth.month + 1,
        );
      case CalendarViewMode.month:
        break;
    }
    if (identical(_visibleCacheReminders, _reminders) &&
        _visibleCacheStart == start &&
        _visibleCacheEnd == endExclusive &&
        _visibleCacheOccurrences != null) {
      _occurrencesByDate = _visibleCacheOccurrences!;
      return;
    }
    _occurrencesByDate = _calendarService.occurrencesBetween(
      _reminders,
      start: start,
      endExclusive: endExclusive,
    );
    _visibleCacheReminders = _reminders;
    _visibleCacheStart = start;
    _visibleCacheEnd = endExclusive;
    _visibleCacheOccurrences = _occurrencesByDate;
  }

  void _refreshUpcomingOccurrences() {
    final now = widget.clock();
    final countdownStart = _dateOnly(now);
    final countdownOccurrences = _calendarService.occurrencesBetween(
      _reminders,
      start: countdownStart,
      endExclusive: countdownStart.add(const Duration(days: 31)),
    );
    _upcomingOccurrences =
        countdownOccurrences.values
            .expand((occurrences) => occurrences)
            .where((occurrence) => occurrence.dateTime.isAfter(now))
            .toList()
          ..sort((first, second) => first.dateTime.compareTo(second.dateTime));
  }

  void _changeMonth(int offset) {
    setState(() => _applyMonthChange(offset));
  }

  void _applyMonthChange(int offset) {
    final nextMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + offset,
    );
    final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
    _monthTransitionDirection = offset.sign;
    _displayedMonth = nextMonth;
    _selectedDate = DateTime(
      nextMonth.year,
      nextMonth.month,
      _selectedDate.day.clamp(1, lastDay),
    );
    _refreshVisibleOccurrences();
  }

  void _startMonthSwipe(PointerDownEvent event) {
    if (_isMonthTransitioning) {
      return;
    }
    _monthSettleController.stop();
    _monthSettleAnimation = null;
    _setMonthDragOffset(Offset.zero);
    _monthGestureDelta = Offset.zero;
    _monthDragAxis = null;
    _monthPointerPosition = event.position;
    _monthPointerId = event.pointer;
    _monthVelocityTracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void _updateMonthSwipe(PointerMoveEvent event) {
    if (_isMonthTransitioning ||
        event.pointer != _monthPointerId ||
        _monthPointerPosition == null) {
      return;
    }
    final delta = event.position - _monthPointerPosition!;
    _monthPointerPosition = event.position;
    _monthGestureDelta += delta;
    _monthVelocityTracker?.addPosition(event.timeStamp, event.position);
    if (_monthDragAxis == null && _monthGestureDelta.distance >= 12) {
      _monthDragAxis =
          _monthGestureDelta.dx.abs() >= _monthGestureDelta.dy.abs()
          ? Axis.horizontal
          : Axis.vertical;
    }
    final axis = _monthDragAxis;
    if (axis == null) {
      return;
    }
    _setMonthDragOffset(
      axis == Axis.horizontal
          ? Offset(_monthGestureDelta.dx, 0)
          : Offset(0, _monthGestureDelta.dy),
    );
  }

  void _endMonthSwipe(Offset velocity, Size size) {
    if (_isMonthTransitioning) {
      return;
    }
    final axis = _monthDragAxis;
    if (axis == null) {
      _monthGestureDelta = Offset.zero;
      return;
    }

    final displacement = axis == Axis.horizontal
        ? _monthDragOffset.dx
        : _monthDragOffset.dy;
    final primaryVelocity = axis == Axis.horizontal ? velocity.dx : velocity.dy;
    final extent = axis == Axis.horizontal ? size.width : size.height;
    final distanceThreshold = extent * (axis == Axis.horizontal ? 0.25 : 0.20);
    final distanceReached = displacement.abs() >= distanceThreshold;
    final velocityReached = primaryVelocity.abs() > 800;
    final shouldCommit = distanceReached || velocityReached;
    final directionValue = distanceReached ? displacement : primaryVelocity;
    final monthChange = shouldCommit ? (directionValue < 0 ? 1 : -1) : null;
    final settlingOffset = shouldCommit
        ? (axis == Axis.horizontal
              ? Offset(-monthChange! * size.width, 0)
              : Offset(0, -monthChange! * size.height))
        : Offset.zero;

    _isMonthTransitioning = true;
    _pendingMonthChange = monthChange;
    _settleMonth(settlingOffset, primaryVelocity);
  }

  void _finishMonthPointer(PointerEvent event, Size size) {
    if (event.pointer != _monthPointerId) {
      return;
    }
    final velocity = _monthVelocityTracker?.getVelocity().pixelsPerSecond;
    _monthPointerId = null;
    _monthPointerPosition = null;
    _monthVelocityTracker = null;
    _endMonthSwipe(velocity ?? Offset.zero, size);
  }

  void _cancelMonthSwipe() {
    _monthPointerId = null;
    _monthPointerPosition = null;
    _monthVelocityTracker = null;
    if (_isMonthTransitioning || _monthDragAxis == null) {
      return;
    }
    _isMonthTransitioning = true;
    _pendingMonthChange = null;
    _settleMonth(Offset.zero, 0);
  }

  /// Springs the drag offset to [target]. [pixelVelocity] is the release
  /// velocity along the drag axis, converted to settle-progress units so the
  /// spring continues from the finger's speed.
  void _settleMonth(Offset target, double pixelVelocity) {
    final begin = _monthDragOffset;
    final travel = _monthDragAxis == Axis.vertical
        ? target.dy - begin.dy
        : target.dx - begin.dx;
    final progressVelocity = travel.abs() < 1e-3 ? 0.0 : pixelVelocity / travel;
    _monthSettleAnimation = Tween<Offset>(
      begin: begin,
      end: target,
    ).animate(_monthSettleController);
    _monthSettleController.value = 0;
    _monthSettleController
        .animateWith(
          SpringSimulation(_monthSettleSpring, 0, 1, progressVelocity),
        )
        .then((_) => _completeMonthSettle());
  }

  void _changePeriod(int offset) {
    switch (_activeViewMode) {
      case CalendarViewMode.year:
        _setYear(_displayedMonth.year + offset);
      case CalendarViewMode.week:
        _changeWeek(offset);
      case CalendarViewMode.threeDay:
      case CalendarViewMode.day:
        _changeDay(offset);
      case CalendarViewMode.schedule:
      case CalendarViewMode.month:
        _changeMonth(offset);
    }
  }

  void _changeDay(int offset) {
    final selectedDate = _selectedDate.add(Duration(days: offset));
    setState(() {
      _monthTransitionDirection = offset.sign;
      _selectedDate = selectedDate;
      _displayedMonth = DateTime(selectedDate.year, selectedDate.month);
      _today = _dateOnly(widget.clock());
      _refreshVisibleOccurrences();
    });
  }

  void _changeWeek(int offset) {
    final selectedDate = _selectedDate.add(Duration(days: offset * 7));
    setState(() {
      _selectedDate = selectedDate;
      _displayedMonth = DateTime(selectedDate.year, selectedDate.month);
      _today = _dateOnly(widget.clock());
      _refreshVisibleOccurrences();
    });
  }

  void _setYear(int year) {
    if (year == _displayedMonth.year) {
      return;
    }
    final lastDay = DateTime(year, _selectedDate.month + 1, 0).day;
    setState(() {
      _monthTransitionDirection = year > _displayedMonth.year ? 1 : -1;
      _displayedMonth = DateTime(year, _displayedMonth.month);
      _selectedDate = DateTime(
        year,
        _selectedDate.month,
        _selectedDate.day.clamp(1, lastDay),
      );
      _refreshVisibleOccurrences();
    });
  }

  Future<void> _pickYear() async {
    final year = await showDialog<int>(
      context: context,
      builder: (_) => _YearPickerDialog(
        selectedYear: _displayedMonth.year,
        currentYear: _today.year,
      ),
    );
    if (year == null || !mounted || year == _displayedMonth.year) {
      return;
    }
    _setYear(year);
  }

  Future<void> _pickDate() async {
    if (_activeViewMode == CalendarViewMode.year) {
      return _pickYear();
    }
    if (_activeViewMode == CalendarViewMode.month) {
      setState(() => _isMonthPickerOpen = !_isMonthPickerOpen);
      return;
    }
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (date != null && mounted) {
      _selectDate(date);
    }
  }

  void _selectDate(DateTime date) {
    final selectedDate = _dateOnly(date);
    setState(() {
      if (selectedDate.year != _displayedMonth.year ||
          selectedDate.month != _displayedMonth.month) {
        _monthTransitionDirection = selectedDate.isAfter(_displayedMonth)
            ? 1
            : -1;
      }
      _selectedDate = selectedDate;
      if (_selectedDate.month != _displayedMonth.month ||
          _selectedDate.year != _displayedMonth.year) {
        _displayedMonth = DateTime(_selectedDate.year, _selectedDate.month);
      }
      _refreshVisibleOccurrences();
    });
  }

  void _returnToToday() {
    final today = _dateOnly(widget.clock());
    setState(() {
      _monthTransitionDirection = today.isBefore(_displayedMonth) ? -1 : 1;
      _today = today;
      _selectedDate = today;
      _displayedMonth = DateTime(today.year, today.month);
      _refreshVisibleOccurrences();
      _refreshUpcomingOccurrences();
    });
  }

  Future<void> _openAddReminder() async {
    final reminder = await Navigator.of(context).push<Reminder>(
      MaterialPageRoute<Reminder>(
        builder: (_) => AddReminderScreen(
          storage: _storage,
          initialDate: _selectedDate,
          navigationDrawer: widget.navigationDrawer,
        ),
      ),
    );
    if (reminder != null && mounted) {
      await _loadReminders(showLoading: true);
    }
  }

  Future<void> _openEditReminder(Reminder reminder) async {
    final updatedReminder = await Navigator.of(context).push<Reminder>(
      MaterialPageRoute<Reminder>(
        builder: (_) => AddReminderScreen(
          reminder: reminder,
          storage: _storage,
          navigationDrawer: widget.navigationDrawer,
        ),
      ),
    );
    if (updatedReminder != null && mounted) {
      await _loadReminders(showLoading: true);
    }
  }

  Future<void> _deleteReminder(Reminder reminder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('Delete reminder?'),
        content: Text('Delete "${reminder.title}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    try {
      await _storage.deleteReminder(reminder.id);
      if (mounted) {
        await _loadReminders(showLoading: true);
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to delete the reminder.')),
        );
      }
    }
  }

  bool _isToday(DateTime date) => _sameDay(date, _today);

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  DateTime _dateOnly(DateTime date) {
    final localDate = date.isUtc ? date.toLocal() : date;
    return DateTime(localDate.year, localDate.month, localDate.day);
  }

  List<CalendarOccurrence> _occurrencesFor(
    DateTime date, [
    Map<DateTime, List<CalendarOccurrence>>? occurrencesByDate,
  ]) => (occurrencesByDate ?? _occurrencesByDate)[_dateOnly(date)] ?? const [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: widget.useInternalNavigationDrawer
          ? widget.navigationDrawer
          : null,
      appBar: _isLoading || _hasLoadError
          ? AppBar(
              title: const Text('Calendar'),
              leading: Builder(
                builder: (context) => IconButton(
                  key: const ValueKey('global-navigation-button'),
                  tooltip: 'Open navigation menu',
                  onPressed: () => AppNavigationDrawerHost.openDrawer(context),
                  icon: const Icon(Icons.menu_rounded),
                ),
              ),
            )
          : null,
      body: SafeArea(child: _buildBody(context)),
      floatingActionButton: FloatingActionButton(
        heroTag: 'calendar-add-reminder',
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        onPressed: _openAddReminder,
        tooltip: 'Add reminder for selected date',
        child: const Icon(Icons.add_rounded, size: 30),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_hasLoadError) {
      final theme = Theme.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                color: theme.colorScheme.error,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                'Unable to load calendar reminders.',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _loadReminders(showLoading: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCalendarHeader(context),
          const SizedBox(height: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.component),
              switchInCurve: AppMotion.standard,
              switchOutCurve: AppMotion.standard,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.08, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: _buildViewContent(
                context,
                key: ValueKey('calendar-view-${_activeViewMode.name}'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewContent(BuildContext context, {required Key key}) {
    return switch (_activeViewMode) {
      CalendarViewMode.schedule => _buildScheduleView(context, key),
      CalendarViewMode.year => _buildYearView(context, key),
      CalendarViewMode.month => _buildMonthView(context, key),
      CalendarViewMode.week => _buildWeekView(context, key),
      CalendarViewMode.threeDay => _buildTimelineView(
        context,
        CalendarViewMode.threeDay,
        key,
      ),
      CalendarViewMode.day => _buildDayView(context, key),
    };
  }

  Widget _buildScheduleView(BuildContext context, Key key) {
    final entries = _occurrencesByDate.entries.toList()
      ..sort((first, second) => first.key.compareTo(second.key));
    entries.removeWhere((entry) => entry.value.isEmpty);

    if (entries.isEmpty) {
      return Center(
        key: key,
        child: Column(
          key: const ValueKey('calendar-schedule-empty'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_available_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No reminders this month',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      );
    }

    return KeyedSubtree(
      key: key,
      child: ListView.builder(
        key: const ValueKey('calendar-schedule-content'),
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 100),
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          final date = entry.key;
          final occurrences = entry.value;
          final isToday = _isToday(date);
          final isSelected = _sameDay(date, _selectedDate);
          final localizations = MaterialLocalizations.of(context);
          final theme = Theme.of(context);

          return Semantics(
            key: ValueKey(
              'calendar-schedule-date-${date.year}-${date.month}-${date.day}',
            ),
            label:
                '${localizations.formatFullDate(date)}, '
                '${occurrences.length} '
                '${occurrences.length == 1 ? 'reminder' : 'reminders'}',
            selected: isSelected,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 72,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          const [
                            'Mon',
                            'Tue',
                            'Wed',
                            'Thu',
                            'Fri',
                            'Sat',
                            'Sun',
                          ][date.weekday - DateTime.monday],
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: isToday || isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () => _selectDate(date),
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? theme.colorScheme.onSurface
                                  : isToday
                                  ? theme.colorScheme.primaryContainer
                                  : Colors.transparent,
                              shape: BoxShape.circle,
                              border: isToday && !isSelected
                                  ? Border.all(
                                      color: theme.colorScheme.primary,
                                      width: 2,
                                    )
                                  : null,
                            ),
                            child: Text(
                              '${date.day}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: isSelected
                                    ? theme.colorScheme.surface
                                    : theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final occurrence in occurrences)
                          _buildScheduleOccurrence(context, occurrence),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScheduleOccurrence(
    BuildContext context,
    CalendarOccurrence occurrence,
  ) {
    final reminder = occurrence.reminder;
    final theme = Theme.of(context);
    final eventColor = CalendarColors.forReminder(reminder.id);
    final surface = eventColor.surface(theme.brightness == Brightness.dark);
    final foreground = eventColor.foreground(
      theme.brightness == Brightness.dark,
    );
    final time = reminder.isAllDay
        ? 'All-day'
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(occurrence.dateTime),
            alwaysUse24HourFormat: true,
          );

    return Semantics(
      button: true,
      label: '${reminder.title}, $time',
      hint: 'Open reminder',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          key: ValueKey(
            'calendar-schedule-${reminder.id}-${occurrence.dateTime}',
          ),
          onTap: () => _openEditReminder(reminder),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        reminder.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        time,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: foreground.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
                if (reminder.recurrenceRule.type != RecurrenceType.none)
                  Semantics(
                    label: 'Repeats',
                    child: Icon(Icons.repeat, size: 18, color: foreground),
                  ),
                if (reminder.notificationMode ==
                    ReminderNotificationMode.alarmAndNotification)
                  Semantics(
                    label: 'Alarm',
                    child: Icon(Icons.alarm, size: 18, color: foreground),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'More actions for ${reminder.title}',
                  iconColor: foreground,
                  onSelected: (action) {
                    if (action == 'edit') {
                      _openEditReminder(reminder);
                    } else if (action == 'delete') {
                      _deleteReminder(reminder);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem<String>(
                      value: 'edit',
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'delete',
                      child: ListTile(
                        leading: Icon(Icons.delete_outline),
                        title: Text('Delete'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _selectMonthFromPicker(DateTime month) {
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final oldMonth = DateTime(_displayedMonth.year, _displayedMonth.month);
    setState(() {
      _displayedMonth = DateTime(month.year, month.month);
      _selectedDate = DateTime(
        month.year,
        month.month,
        _selectedDate.day.clamp(1, lastDay),
      );
      _monthTransitionDirection = month.isAfter(oldMonth) ? 1 : -1;
      _refreshVisibleOccurrences();
    });
  }

  Widget _buildMonthPickerStrip(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = DateTime(_displayedMonth.year, _displayedMonth.month);
    final months = [
      DateTime(current.year, current.month - 2),
      DateTime(current.year, current.month - 1),
      current,
      DateTime(current.year, current.month + 1),
    ];
    final yearChip = current.month >= DateTime.october
        ? current.year + 1
        : current.year;
    final followingMonths = [
      DateTime(current.year, current.month + 2),
      DateTime(current.year, current.month + 3),
      DateTime(current.year, current.month + 4),
    ];

    Widget monthTab(DateTime month) {
      final selected =
          month.year == current.year && month.month == current.month;
      return Semantics(
        key: ValueKey('calendar-month-tab-${month.year}-${month.month}'),
        button: true,
        selected: selected,
        label: 'Select ${_calendarMonthNames[month.month - 1]} ${month.year}',
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _selectMonthFromPicker(month),
          child: AnimatedContainer(
            duration: AppMotion.resolve(context, AppMotion.interaction),
            curve: Curves.easeOutCubic,
            height: 36,
            constraints: const BoxConstraints(minWidth: 64),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? colors.surfaceContainerHigh
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              _calendarMonthNames[month.month - 1].substring(0, 3),
              style: theme.textTheme.titleSmall?.copyWith(
                color: selected ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('calendar-month-picker'),
      height: 54,
      alignment: Alignment.center,
      child: ListView(
        key: const ValueKey('calendar-month-picker-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final month in months.take(3)) monthTab(month),
          monthTab(months[3]),
          Semantics(
            key: ValueKey('calendar-year-tab-$yearChip'),
            button: true,
            label: 'Select year $yearChip',
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _pickYear,
              child: Container(
                height: 36,
                constraints: const BoxConstraints(minWidth: 58),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '$yearChip',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          for (final month in followingMonths) monthTab(month),
        ],
      ),
    );
  }

  Widget _buildMonthView(BuildContext context, Key key) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isMonthPickerOpen) _buildMonthPickerStrip(context),
        _buildWeekdayHeader(context),
        Expanded(
          child: _buildMonthSwipeRegion(
            context,
            month: _displayedMonth,
            buildMonth: (month, selectedDate, isPreview) {
              final grid = _buildMonthGridCard(
                context,
                monthOnly: true,
                monthContext: month,
                selectedDateContext: selectedDate,
                occurrencesByDateContext: _occurrencesByDate,
                exposeGridKey: !isPreview,
                transparentSurface: true,
                key: ValueKey('calendar-month-${month.year}-${month.month}'),
              );
              if (isPreview) {
                return grid;
              }
              return AnimatedSwitcher(
                duration: _skipNextMonthSwitcherTransition
                    ? Duration.zero
                    : AppMotion.resolve(context, AppMotion.screen),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: _buildMonthTransition,
                child: grid,
              );
            },
          ),
        ),
      ],
    );
  }

  DateTime _selectedDateInMonth(DateTime month) => DateTime(
    month.year,
    month.month,
    _selectedDate.day.clamp(1, DateTime(month.year, month.month + 1, 0).day),
  );

  Widget _buildMonthSwipeRegion(
    BuildContext context, {
    required DateTime month,
    required Widget Function(
      DateTime month,
      DateTime selectedDate,
      bool isPreview,
    )
    buildMonth,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        // Built once per parent rebuild so drag frames only reposition these widgets.
        final previousMonth = DateTime(month.year, month.month - 1);
        final nextMonth = DateTime(month.year, month.month + 1);
        final current = buildMonth(month, _selectedDate, false);
        final previous = buildMonth(
          previousMonth,
          _selectedDateInMonth(previousMonth),
          true,
        );
        final next = buildMonth(
          nextMonth,
          _selectedDateInMonth(nextMonth),
          true,
        );
        return ClipRect(
          child: Listener(
            key: const ValueKey('calendar-month-swipe-region'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: _startMonthSwipe,
            onPointerMove: _updateMonthSwipe,
            onPointerUp: (event) => _finishMonthPointer(event, size),
            onPointerCancel: (_) => _cancelMonthSwipe(),
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _monthSettleController,
                _monthDragNotifier,
              ]),
              builder: (context, child) {
                final offset = _monthSettleAnimation?.value ?? _monthDragOffset;
                final axis = _monthDragAxis;
                final monthChange =
                    _pendingMonthChange ??
                    ((axis == Axis.horizontal ? offset.dx : offset.dy) < 0
                        ? 1
                        : -1);
                final currentPosition = Offset(
                  size.width == 0 ? 0 : offset.dx / size.width,
                  size.height == 0 ? 0 : offset.dy / size.height,
                );
                final neighborOffset = axis == Axis.horizontal
                    ? Offset(offset.dx + monthChange * size.width, 0)
                    : Offset(0, offset.dy + monthChange * size.height);
                final neighborPosition = Offset(
                  size.width == 0 ? 0 : neighborOffset.dx / size.width,
                  size.height == 0 ? 0 : neighborOffset.dy / size.height,
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (axis != null)
                      SlideTransition(
                        position: AlwaysStoppedAnimation(neighborPosition),
                        child: RepaintBoundary(
                          child: monthChange < 0 ? previous : next,
                        ),
                      ),
                    SlideTransition(
                      position: AlwaysStoppedAnimation(currentPosition),
                      child: RepaintBoundary(child: current),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildMonthTransition(Widget child, Animation<double> animation) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final direction = animation.status == AnimationStatus.reverse
              ? -_monthTransitionDirection
              : _monthTransitionDirection;
          final position = AlwaysStoppedAnimation(
            Offset(direction * (1 - animation.value), 0),
          );
          return SlideTransition(position: position, child: child);
        },
      ),
    );
  }

  Widget _buildYearView(BuildContext context, Key key) {
    final year = _displayedMonth.year;
    final direction = _monthTransitionDirection;
    return AnimatedSwitcher(
      key: key,
      duration: AppMotion.resolve(context, AppMotion.component),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey('calendar-year-$year');
        final offset = Tween<Offset>(
          begin: Offset(0, incoming ? 0.08 * direction : -0.08 * direction),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offset, child: child),
        );
      },
      child: _buildYearMonths(context, year),
    );
  }

  Widget _buildYearMonths(BuildContext context, int year) {
    return LayoutBuilder(
      key: ValueKey('calendar-year-$year'),
      builder: (context, constraints) {
        const horizontalPadding = 2.0;
        const verticalPadding = 8.0;
        const bottomPadding = 64.0;
        const spacing = 8.0;
        final monthWidth =
            (constraints.maxWidth - horizontalPadding * 2 - spacing * 2) / 3;
        final monthHeight =
            (constraints.maxHeight -
                verticalPadding -
                bottomPadding -
                spacing * 3) /
            4;
        // Content fits the viewport; bouncing physics gives a spring-back
        // overscroll instead of changing the year.
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(
            horizontalPadding,
            verticalPadding,
            horizontalPadding,
            bottomPadding,
          ),
          child: RepaintBoundary(
            child: Column(
              children: [
                for (var row = 0; row < 4; row++) ...[
                  if (row > 0) const SizedBox(height: spacing),
                  SizedBox(
                    height: monthHeight,
                    child: Row(
                      children: [
                        for (var col = 0; col < 3; col++) ...[
                          if (col > 0) const SizedBox(width: spacing),
                          SizedBox(
                            width: monthWidth,
                            child: RepaintBoundary(
                              child: _buildMiniMonth(
                                context,
                                DateTime(year, row * 3 + col + 1),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMiniMonth(BuildContext context, DateTime month) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final firstDay = DateTime(month.year, month.month);
    final leadingDays = firstDay.weekday % DateTime.daysPerWeek;
    final dayCount = DateTime(month.year, month.month + 1, 0).day;
    final rows = (leadingDays + dayCount + 6) ~/ 7;
    final localizations = MaterialLocalizations.of(context);
    final dayStyle = (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
      fontSize: 7,
      height: 1,
    );
    return Column(
      children: [
        SizedBox(
          height: 22,
          child: Semantics(
            button: true,
            label: 'Open ${_calendarMonthNames[month.month - 1]} ${month.year}',
            child: InkWell(
              key: ValueKey('calendar-year-month-${month.year}-${month.month}'),
              borderRadius: BorderRadius.circular(4),
              onTap: () => _openMonthFromYear(month),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _calendarShortMonthNames[month.month - 1],
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 14,
          child: Row(
            children: [
              for (final weekday in MaterialLocalizations.of(
                context,
              ).narrowWeekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      weekday,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              for (var row = 0; row < rows; row++)
                Expanded(
                  child: Row(
                    children: [
                      for (var col = 0; col < 7; col++)
                        Expanded(
                          child: _buildYearDay(
                            month,
                            row * 7 + col - leadingDays + 1,
                            dayCount,
                            dayStyle,
                            colors,
                            localizations,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildYearDay(
    DateTime month,
    int day,
    int dayCount,
    TextStyle style,
    ColorScheme colors,
    MaterialLocalizations localizations,
  ) {
    if (day < 1 || day > dayCount) {
      return const SizedBox.shrink();
    }
    final date = DateTime(month.year, month.month, day);
    final selected = _sameDay(date, _selectedDate);
    final today = _isToday(date);
    final eventCount = _occurrencesFor(date).length;
    final hasEvents = eventCount > 0;
    return Semantics(
      key: ValueKey('calendar-day-${date.year}-${date.month}-${date.day}'),
      button: true,
      selected: selected,
      label: [
        localizations.formatFullDate(date),
        if (today) 'today',
        if (selected) 'selected',
        if (hasEvents) '$eventCount reminders',
      ].join(', '),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectDate(date),
        child: Center(
          child: DecoratedBox(
            key: ValueKey(
              'calendar-day-marker-${date.year}-${date.month}-${date.day}',
            ),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? colors.primary : null,
              border: today && !selected
                  ? Border.all(color: colors.primary.withValues(alpha: 0.7))
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.all(1.5),
              child: Text(
                key: ValueKey(
                  'calendar-day-number-${date.year}-${date.month}-${date.day}',
                ),
                '$day',
                style: style.copyWith(
                  color: selected
                      ? colors.onPrimary
                      : hasEvents
                      ? colors.primary
                      : colors.onSurface,
                  fontWeight: selected || today || hasEvents
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openMonthFromYear(DateTime month) {
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    setState(() {
      _displayedMonth = DateTime(month.year, month.month);
      _selectedDate = DateTime(
        month.year,
        month.month,
        _selectedDate.day.clamp(1, lastDay),
      );
      _refreshVisibleOccurrences();
    });
    _selectViewMode(CalendarViewMode.month);
  }

  Widget _buildTimelineView(
    BuildContext context,
    CalendarViewMode mode,
    Key key,
  ) {
    final dates = List.generate(
      3,
      (index) => _selectedDate.add(Duration(days: index - 1)),
    );
    return GestureDetector(
      key: const ValueKey('calendar-three-day-swipe-region'),
      onHorizontalDragStart: (_) => _weekSwipeDelta = 0,
      onHorizontalDragUpdate: (details) => _weekSwipeDelta += details.delta.dx,
      onHorizontalDragEnd: (details) {
        final delta = _weekSwipeDelta;
        final velocity = details.primaryVelocity ?? 0;
        _weekSwipeDelta = 0;
        if (delta.abs() >= 48 || velocity.abs() >= 700) {
          _changeDay((delta != 0 ? delta : velocity) < 0 ? 1 : -1);
        }
      },
      child: Column(
        key: key,
        children: [
          _buildTimelineDateSelector(context, dates, _selectDate),
          Expanded(
            child: AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.screen),
              switchInCurve: AppMotion.enter,
              switchOutCurve: AppMotion.enter,
              child: _buildMultiDayReminderList(context, mode, dates),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMultiDayReminderList(
    BuildContext context,
    CalendarViewMode mode,
    List<DateTime> dates,
  ) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    return ListView.builder(
      key: ValueKey('calendar-reminders-${mode.name}'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      itemCount: dates.length,
      itemBuilder: (context, index) {
        final date = dates[index];
        final occurrences = _occurrencesFor(date);
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  localizations.formatFullDate(date),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (occurrences.isEmpty)
                Text(
                  'No reminders',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else ...[
                for (final occurrence in occurrences.where(
                  (item) => item.reminder.isAllDay,
                ))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildEventRow(context, occurrence),
                  ),
                ..._calendarEngine
                    .overlapLayout(occurrences)
                    .segments
                    .map(
                      (segment) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _buildEventRow(
                          context,
                          segment.occurrence,
                          durationMinutes: segment.durationMinutes,
                          lane: segment.lane,
                          laneCount: segment.laneCount,
                        ),
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildWeekView(BuildContext context, Key key) {
    final dates = List.generate(
      7,
      (index) => _weekStart(_selectedDate).add(Duration(days: index)),
    );
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final colors = theme.colorScheme;
    final weekStart = _weekStart(_selectedDate);
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              key: const ValueKey('calendar-previous-week'),
              tooltip: 'Previous week',
              onPressed: () => _changeWeek(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${localizations.formatShortDate(dates.first)} – '
                '${localizations.formatShortDate(dates.last)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
            ),
            TextButton(
              key: const ValueKey('calendar-week-today'),
              onPressed: _returnToToday,
              child: const Text('Today'),
            ),
            IconButton(
              key: const ValueKey('calendar-next-week'),
              tooltip: 'Next week',
              onPressed: () => _changeWeek(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        SizedBox(
          height: 66,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final date in dates)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: _buildWeekDaySummary(context, date),
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        Expanded(
          child: GestureDetector(
            key: const ValueKey('calendar-week-swipe-region'),
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => _weekSwipeDelta = 0,
            onHorizontalDragUpdate: (details) {
              _weekSwipeDelta += details.delta.dx;
            },
            onHorizontalDragEnd: (details) {
              final delta = _weekSwipeDelta;
              final velocity = details.primaryVelocity ?? 0;
              _weekSwipeDelta = 0;
              if (delta.abs() >= 48 || velocity.abs() >= 700) {
                _changeWeek((delta != 0 ? delta : velocity) < 0 ? 1 : -1);
              }
            },
            child: AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.screen),
              child: Row(
                key: ValueKey('calendar-week-columns-$weekStart'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < dates.length; index++)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            right: BorderSide(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.55,
                              ),
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            Expanded(
                              child: _buildWeekEventsList(
                                context,
                                dates[index],
                                key: ValueKey(
                                  'calendar-week-events-'
                                  '${dates[index].year}-'
                                  '${dates[index].month}-'
                                  '${dates[index].day}',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWeekDaySummary(BuildContext context, DateTime date) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final count = _occurrencesFor(date).length;
    final selected = _sameDay(date, _selectedDate);
    final today = _isToday(date);
    return Semantics(
      key: ValueKey(
        'calendar-timeline-date-${date.year}-${date.month}-${date.day}',
      ),
      button: true,
      selected: selected,
      label: [
        localizations.formatFullDate(date),
        if (today) 'today',
        if (selected) 'selected',
        count == 0
            ? 'No reminders'
            : '$count ${count == 1 ? 'reminder' : 'reminders'}',
      ].join(', '),
      hint: 'Select date',
      child: Tooltip(
        message: count == 0
            ? 'No reminders'
            : '$count ${count == 1 ? 'reminder' : 'reminders'}',
        child: AnimatedContainer(
          key: ValueKey(
            'calendar-week-date-cell-${date.year}-${date.month}-${date.day}',
          ),
          duration: AppMotion.resolve(context, AppMotion.interaction),
          decoration: BoxDecoration(
            color: selected
                ? colors.primary
                : today
                ? colors.primaryContainer.withValues(alpha: 0.22)
                : null,
            borderRadius: BorderRadius.circular(8),
            border: today
                ? Border.all(
                    color: selected ? colors.onPrimary : colors.primary,
                    width: 1.5,
                  )
                : null,
          ),
          child: InkWell(
            onTap: () => _selectDate(date),
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 66,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _calendarShortWeekdayNames[date.weekday % 7],
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontSize: 9,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${date.day}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected
                          ? colors.onPrimary
                          : today
                          ? colors.primary
                          : colors.onSurface,
                      fontWeight: selected || today
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWeekEventsList(
    BuildContext context,
    DateTime date, {
    required Key key,
  }) {
    final occurrences = _occurrencesFor(date);
    final allDay = occurrences
        .where((occurrence) => occurrence.reminder.isAllDay)
        .toList();
    final timedLayout = _calendarEngine.overlapLayout(occurrences);
    final itemCount = allDay.length + timedLayout.segments.length;
    return ListView.builder(
      key: key,
      padding: const EdgeInsets.fromLTRB(1, 4, 1, 32),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index < allDay.length) {
          return _buildWeekEvent(context, allDay[index]);
        }
        final segment = timedLayout.segments[index - allDay.length];
        return _buildWeekEvent(
          context,
          segment.occurrence,
          lane: segment.lane,
          laneCount: segment.laneCount,
        );
      },
    );
  }

  Widget _buildWeekEvent(
    BuildContext context,
    CalendarOccurrence occurrence, {
    int lane = 0,
    int laneCount = 1,
  }) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = CalendarColors.forReminder(occurrence.reminder.id);
    final reminder = occurrence.reminder;
    final isAllDay = reminder.isAllDay;
    final time = isAllDay
        ? 'All-day'
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(occurrence.dateTime),
            alwaysUse24HourFormat: true,
          );
    final isRecurring = reminder.recurrenceRule.type != RecurrenceType.none;
    final isAlarm =
        reminder.notificationMode ==
        ReminderNotificationMode.alarmAndNotification;
    final durationHeight = isAllDay
        ? 56.0
        : (reminder.durationMinutes / 60 * 48).clamp(48.0, 192.0).toDouble();
    return Semantics(
      key: ValueKey(
        'calendar-week-event-${reminder.id}-${occurrence.dateTime}',
      ),
      button: true,
      label: [
        time,
        reminder.title,
        if (isRecurring) 'repeats',
        if (isAlarm) 'alarm',
      ].join(', '),
      child: Tooltip(
        message: '${reminder.title}, $time',
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: colors.surface(dark),
            borderRadius: BorderRadius.circular(5),
            child: InkWell(
              onTap: () => _openEditReminder(reminder),
              borderRadius: BorderRadius.circular(5),
              child: Container(
                constraints: BoxConstraints(minHeight: durationHeight),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border(
                    left: BorderSide(color: colors.foreground(dark), width: 2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      time,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.foreground(dark),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      reminder.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 12,
                        height: 1.15,
                      ),
                    ),
                    if (isRecurring || isAlarm)
                      Row(
                        children: [
                          if (isRecurring)
                            Icon(
                              Icons.repeat_rounded,
                              size: 9,
                              color: colors.foreground(dark),
                            ),
                          if (isAlarm)
                            Icon(
                              Icons.alarm_outlined,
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
      ),
    );
  }

  Widget _buildDayView(BuildContext context, Key key) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final occurrences = _occurrencesFor(_selectedDate);
    final allDayOccurrences = occurrences
        .where((occurrence) => occurrence.reminder.isAllDay)
        .toList();
    final timedLayout = _calendarEngine.overlapLayout(occurrences);
    final count = occurrences.length;
    final countLabel = count == 0
        ? 'No reminders'
        : '$count ${count == 1 ? 'reminder' : 'reminders'}';
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                localizations.formatFullDate(_selectedDate),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                countLabel,
                key: const ValueKey('calendar-day-reminder-count'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (allDayOccurrences.isNotEmpty)
                Padding(
                  key: const ValueKey('calendar-day-all-day-list'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'All-day',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final occurrence in allDayOccurrences)
                        _buildDayEventListItem(context, occurrence),
                    ],
                  ),
                ),
              if (timedLayout.segments.isEmpty && allDayOccurrences.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      'No reminders',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    key: const ValueKey('calendar-day-event-list'),
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 100),
                    itemCount: timedLayout.segments.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final segment = timedLayout.segments[index];
                      return _buildDayEventListItem(
                        context,
                        segment.occurrence,
                        durationMinutes: segment.durationMinutes,
                        lane: segment.lane,
                        laneCount: segment.laneCount,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDayEventListItem(
    BuildContext context,
    CalendarOccurrence occurrence, {
    int? durationMinutes,
    int lane = 0,
    int laneCount = 1,
  }) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final reminder = occurrence.reminder;
    final eventColor = CalendarColors.forReminder(reminder.id);
    final isAllDay = reminder.isAllDay;
    final isAlarm =
        reminder.notificationMode ==
        ReminderNotificationMode.alarmAndNotification;
    final time = isAllDay
        ? 'All-day'
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(occurrence.dateTime),
            alwaysUse24HourFormat: true,
          );
    final effectiveDuration = durationMinutes ?? reminder.durationMinutes;
    final durationHeight = isAllDay
        ? 56.0
        : (effectiveDuration / 60 * 48).clamp(48.0, 192.0).toDouble();
    final laneInset = laneCount > 1 ? lane * 4.0 : 0.0;
    final laneEndInset = laneCount > 1 ? (laneCount - lane - 1) * 4.0 : 0.0;

    return Semantics(
      key: ValueKey(
        'calendar-day-event-${reminder.id}-${occurrence.dateTime.toIso8601String()}',
      ),
      button: true,
      label: [
        isAlarm ? 'Alarm' : 'Reminder',
        time,
        reminder.title,
        if (reminder.recurrenceRule.type != RecurrenceType.none) 'repeats',
      ].join(', '),
      child: Padding(
        padding: EdgeInsets.only(
          left: laneInset,
          right: laneEndInset,
          bottom: isAllDay ? 6 : 0,
        ),
        child: Material(
          color: eventColor.surface(dark),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openEditReminder(reminder),
            child: Container(
              constraints: BoxConstraints(minHeight: durationHeight),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(
                      time,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: eventColor.foreground(dark),
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    isAlarm ? Icons.alarm_rounded : Icons.event_note_outlined,
                    size: 18,
                    color: eventColor.foreground(dark),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      reminder.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (reminder.recurrenceRule.type != RecurrenceType.none)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Semantics(
                        label: 'Repeats',
                        child: Icon(
                          Icons.repeat_rounded,
                          size: 16,
                          color: eventColor.foreground(dark),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineDateSelector(
    BuildContext context,
    List<DateTime> dates,
    ValueChanged<DateTime> onDateSelected,
  ) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      height: textScale >= 1.5 ? 72 : 64,
      child: Row(
        children: [
          for (final date in dates)
            Expanded(
              child: Semantics(
                key: ValueKey(
                  'calendar-timeline-date-${date.year}-${date.month}-${date.day}',
                ),
                button: true,
                selected: _sameDay(date, _selectedDate),
                label: localizations.formatFullDate(date),
                child: InkWell(
                  onTap: () => onDateSelected(date),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: AppMotion.resolve(context, AppMotion.interaction),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: _sameDay(date, _selectedDate)
                          ? theme.colorScheme.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          localizations.narrowWeekdays[date.weekday % 7],
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _sameDay(date, _selectedDate)
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${date.day}',
                          maxLines: 1,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: _sameDay(date, _selectedDate)
                                ? theme.colorScheme.primary
                                : null,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCalendarHeader(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final periodTitle = _calendarPeriodTitle(context);
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Builder(
            builder: (context) => IconButton(
              key: const ValueKey('global-navigation-button'),
              tooltip: 'Open navigation menu',
              onPressed: () => AppNavigationDrawerHost.openDrawer(context),
              icon: const Icon(Icons.menu_rounded),
            ),
          ),
          if (_activeViewMode == CalendarViewMode.week ||
              _activeViewMode == CalendarViewMode.day)
            IconButton(
              key: const ValueKey('calendar-hierarchy-back'),
              tooltip: _activeViewMode == CalendarViewMode.day
                  ? 'Back to Week'
                  : 'Back to Month',
              onPressed: () => _selectViewMode(
                _activeViewMode == CalendarViewMode.day
                    ? CalendarViewMode.week
                    : CalendarViewMode.month,
              ),
              icon: const Icon(Icons.chevron_left),
            ),
          Expanded(
            child: Semantics(
              button: true,
              label: _activeViewMode == CalendarViewMode.year
                  ? 'Choose year ${_displayedMonth.year}'
                  : 'Choose ${localizations.formatMonthYear(_displayedMonth)}',
              child: InkWell(
                key: const ValueKey('calendar-select-date'),
                borderRadius: BorderRadius.circular(8),
                onTap: _pickDate,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedSwitcher(
                    duration: AppMotion.resolve(context, AppMotion.interaction),
                    child: Row(
                      key: ValueKey(
                        'calendar-month-title-${_displayedMonth.year}-'
                        '${_displayedMonth.month}',
                      ),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            periodTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        if (_activeViewMode == CalendarViewMode.month) ...[
                          const SizedBox(width: 4),
                          AnimatedRotation(
                            turns: _isMonthPickerOpen ? 0.5 : 0,
                            duration: AppMotion.resolve(
                              context,
                              AppMotion.interaction,
                            ),
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 22,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          CalendarViewSelector(
            selectedMode: _activeViewMode,
            onSelected: _selectViewMode,
          ),
          _buildMoreMenu(),
        ],
      ),
    );
  }

  String _calendarPeriodTitle(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    switch (_activeViewMode) {
      case CalendarViewMode.year:
        return '${_displayedMonth.year}';
      case CalendarViewMode.threeDay:
        final start = _selectedDate.subtract(const Duration(days: 1));
        final end = _selectedDate.add(const Duration(days: 1));
        if (start.year == end.year && start.month == end.month) {
          return '${_threeDayShortMonth(start)} ${start.day}-${end.day}, '
              '${end.year}';
        }
        if (start.year == end.year) {
          return '${_threeDayShortMonth(start)} ${start.day}-'
              '${_threeDayShortMonth(end)} ${end.day}, ${end.year}';
        }
        return '${_threeDayShortMonth(start)} ${start.day}-'
            '${_threeDayShortMonth(end)} ${end.day}, ${end.year}';
      case CalendarViewMode.day:
        return localizations.formatMediumDate(_selectedDate);
      case CalendarViewMode.schedule:
      case CalendarViewMode.month:
      case CalendarViewMode.week:
        return _calendarMonthNames[_displayedMonth.month - 1];
    }
  }

  String _threeDayShortMonth(DateTime date) {
    final name = _calendarShortMonthNames[date.month - 1];
    return name == 'Sept' ? 'Sep' : name;
  }

  Widget _buildMoreMenu() {
    if (widget.appMenu case final appMenu?) {
      return appMenu;
    }
    return PopupMenuButton<String>(
      tooltip: 'More calendar views',
      icon: const Icon(Icons.more_vert),
      onSelected: (value) {
        if (value == 'today') {
          _returnToToday();
        } else if (value == 'countdown') {
          _showCountdownSheet();
        } else if (value == 'previous-month') {
          _changePeriod(-1);
        } else if (value == 'next-month') {
          _changePeriod(1);
        }
      },
      itemBuilder: (context) {
        final period = switch (_activeViewMode) {
          CalendarViewMode.year => 'year',
          CalendarViewMode.week => 'week',
          CalendarViewMode.threeDay => 'day',
          CalendarViewMode.day => 'day',
          CalendarViewMode.schedule => 'month',
          CalendarViewMode.month => 'month',
        };
        return [
          const PopupMenuItem(
            value: 'countdown',
            child: ListTile(
              leading: Icon(Icons.hourglass_bottom),
              title: Text('Countdown'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const PopupMenuItem(
            value: 'today',
            child: ListTile(
              leading: Icon(Icons.today_outlined),
              title: Text('Go to Today'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'previous-month',
            child: ListTile(
              leading: const Icon(Icons.chevron_left),
              title: Text('Previous $period'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          PopupMenuItem(
            value: 'next-month',
            child: ListTile(
              leading: const Icon(Icons.chevron_right),
              title: Text('Next $period'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ];
      },
    );
  }

  Widget _buildWeekdayHeader(BuildContext context, {bool compact = false}) {
    final localizations = MaterialLocalizations.of(context);
    const sundayFirstIndexes = [0, 1, 2, 3, 4, 5, 6];
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
    );
    return SizedBox(
      height: compact ? 18 : 26,
      child: Row(
        children: [
          for (var index = 0; index < sundayFirstIndexes.length; index++)
            Expanded(
              child: Center(
                child: Text(
                  compact
                      ? localizations.narrowWeekdays[sundayFirstIndexes[index]]
                      : _calendarShortWeekdayNames[index],
                  style: style?.copyWith(fontSize: compact ? 7 : 12),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMonthGridCard(
    BuildContext context, {
    Key? key,
    bool monthOnly = false,
    bool compact = false,
    bool twoWeekPreview = false,
    DateTime? monthContext,
    DateTime? selectedDateContext,
    Map<DateTime, List<CalendarOccurrence>>? occurrencesByDateContext,
    bool exposeGridKey = true,
    bool transparentSurface = false,
    bool tapOpensDay = false,
  }) {
    return LayoutBuilder(
      key: key ?? ValueKey('calendar-month-grid-$monthOnly-$twoWeekPreview'),
      builder: (context, constraints) {
        final cellCount = twoWeekPreview ? 14 : _monthGridCellCount();
        final rowCount = cellCount ~/ 7;
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final effectiveCompact = compact || textScale >= 1.5;
        final surfacePadding = transparentSurface
            ? 0.0
            : effectiveCompact
            ? 2.0
            : 4.0;
        final cellExtent =
            (constraints.maxHeight - surfacePadding * 2) / rowCount;
        final firstGridDate = twoWeekPreview
            ? _weekStart(_selectedDate).subtract(const Duration(days: 7))
            : _monthGridStartDate(monthContext ?? _displayedMonth);
        final grid = GridView.builder(
          key: ValueKey(
            twoWeekPreview
                ? 'calendar-week-preview'
                : exposeGridKey
                ? 'calendar-month-grid'
                : 'calendar-month-grid-preview',
          ),
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cellCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: cellExtent,
          ),
          itemBuilder: (context, index) {
            final date = firstGridDate.add(Duration(days: index));
            return _buildDateCell(
              context,
              date,
              monthOnly: monthOnly,
              compact: effectiveCompact,
              monthContext: monthContext,
              selectedDateContext: selectedDateContext,
              occurrencesByDateContext: occurrencesByDateContext,
              eventAreaHeight: cellExtent * 0.2,
              tapOpensDay: tapOpensDay,
            );
          },
        );
        if (transparentSurface) {
          return grid;
        }
        return PremiumSurface(
          padding: EdgeInsets.all(surfacePadding),
          radius: AppRadius.section,
          elevation: AppElevation.subtle,
          child: grid,
        );
      },
    );
  }

  int _monthGridCellCount() {
    return 42;
  }

  DateTime _monthGridStartDate(DateTime month) {
    final firstOfMonth = DateTime(month.year, month.month);
    return firstOfMonth.subtract(
      Duration(days: firstOfMonth.weekday % DateTime.daysPerWeek),
    );
  }

  void _showCountdownSheet() {
    _refreshUpcomingOccurrences();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: _buildCountdownSheet(),
      ),
    );
  }

  Widget _buildCountdownSheet() {
    return DraggableScrollableSheet(
      key: const ValueKey('calendar-countdown-sheet'),
      initialChildSize: 0.14,
      minChildSize: 0.1,
      maxChildSize: 0.7,
      snap: true,
      snapSizes: const [0.14, 0.42],
      builder: (context, scrollController) {
        final theme = Theme.of(context);
        final localizations = MaterialLocalizations.of(context);
        return Material(
          color: theme.colorScheme.surfaceContainerLow,
          elevation: 3,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListView(
            key: const ValueKey('calendar-countdown-content'),
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Center(
                child: Semantics(
                  container: true,
                  label: 'Countdown panel drag handle',
                  child: Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.4,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Countdown',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (_upcomingOccurrences.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'No upcoming reminders',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final occurrence in _upcomingOccurrences.take(12))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.event_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(
                      occurrence.reminder.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${localizations.formatMediumDate(occurrence.dateTime)} · '
                      '${TimeOfDay.fromDateTime(occurrence.dateTime).format(context)}',
                    ),
                    onTap: () => _openEditReminder(occurrence.reminder),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDateCell(
    BuildContext context,
    DateTime date, {
    required bool monthOnly,
    bool compact = false,
    DateTime? monthContext,
    DateTime? selectedDateContext,
    Map<DateTime, List<CalendarOccurrence>>? occurrencesByDateContext,
    required double eventAreaHeight,
    bool tapOpensDay = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final occurrences = _occurrencesFor(date, occurrencesByDateContext);
    final selected = _sameDay(date, selectedDateContext ?? _selectedDate);
    final today = _isToday(date);
    final displayedMonth = monthContext ?? _displayedMonth;
    final inDisplayedMonth =
        date.month == displayedMonth.month && date.year == displayedMonth.year;
    final weekend =
        date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
    final isDark = theme.brightness == Brightness.dark;
    final selectedSurface = isDark ? const Color(0xFFF7F8FA) : colors.primary;
    final markerExtent = compact
        ? 11.0
        : eventAreaHeight <= 12
        ? (eventAreaHeight * 3).clamp(17.0, 30.0).toDouble()
        : 36.0;
    final dateColor = !inDisplayedMonth
        ? colors.onSurfaceVariant.withValues(alpha: 0.45)
        : selected
        ? isDark
              ? const Color(0xFF171717)
              : colors.onPrimary
        : today
        ? colors.onSurface
        : weekend
        ? colors.tertiary
        : colors.onSurface;
    final eventCount = occurrences.length;
    final fullDate = MaterialLocalizations.of(context).formatFullDate(date);

    return Semantics(
      key: ValueKey('calendar-day-${date.year}-${date.month}-${date.day}'),
      button: true,
      selected: selected,
      hint: tapOpensDay
          ? 'Open day schedule'
          : monthOnly
          ? 'Double tap to open this week'
          : null,
      label: [
        fullDate,
        if (today) 'today',
        if (selected) 'selected',
        if (eventCount > 0)
          '$eventCount ${eventCount == 1 ? 'reminder' : 'reminders'}',
      ].join(', '),
      child: AnimatedContainer(
        key: ValueKey(
          'calendar-day-cell-${date.year}-${date.month}-${date.day}',
        ),
        duration: AppMotion.resolve(context, AppMotion.interaction),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected
              ? selectedSurface
              : today
              ? colors.primaryContainer.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: today
              ? Border.all(
                  color: selected
                      ? isDark
                            ? selectedSurface
                            : colors.onPrimary
                      : isDark
                      ? colors.onSurface
                      : colors.primary,
                  width: 1.5,
                )
              : null,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            if (tapOpensDay) {
              _openDayDetails(date);
            } else {
              _selectDate(date);
            }
          },
          onDoubleTap: () {
            if (monthOnly && !tapOpensDay) {
              _selectDate(date);
              _selectViewMode(CalendarViewMode.week);
            }
          },
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 1 : 2,
              compact ? 0 : 2,
              compact ? 1 : 2,
              compact ? 0 : 1,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AnimatedContainer(
                  key: ValueKey(
                    'calendar-day-marker-${date.year}-${date.month}-${date.day}',
                  ),
                  duration: AppMotion.resolve(context, AppMotion.interaction),
                  curve: Curves.easeOutCubic,
                  width: markerExtent,
                  height: markerExtent,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(shape: BoxShape.circle),
                  child: AnimatedDefaultTextStyle(
                    duration: AppMotion.resolve(context, AppMotion.interaction),
                    curve: Curves.easeOutCubic,
                    style:
                        (compact
                                ? theme.textTheme.labelSmall
                                : theme.textTheme.labelMedium ??
                                      theme.textTheme.bodyMedium ??
                                      const TextStyle())!
                            .copyWith(
                              color: selected ? colors.onPrimary : dateColor,
                              fontWeight: selected || today
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontSize: compact ? 7 : 16,
                              height: compact ? 1 : null,
                            ),
                    child: Text(
                      key: ValueKey(
                        'calendar-day-number-${date.year}-${date.month}-${date.day}',
                      ),
                      MaterialLocalizations.of(context).formatDecimal(date.day),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ),
                if (monthOnly)
                  SizedBox(
                    key: ValueKey(
                      'calendar-month-event-area-${date.year}-'
                      '${date.month}-${date.day}',
                    ),
                    height: eventAreaHeight,
                    child: _buildMonthCellEvents(
                      context,
                      occurrences,
                      compact: compact,
                      eventAreaHeight: eventAreaHeight,
                      selected: selected,
                    ),
                  )
                else if (compact)
                  SizedBox(
                    height: 1,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final occurrence in occurrences.take(3))
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: Container(
                              width: 2,
                              height: 2,
                              decoration: BoxDecoration(
                                color:
                                    CalendarColors.forReminder(
                                      occurrence.reminder.id,
                                    ).foreground(
                                      theme.brightness == Brightness.dark,
                                    ),
                                shape: BoxShape.circle,
                                border: selected
                                    ? Border.all(color: colors.onPrimary)
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else ...[
                  const SizedBox(height: 2),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 3,
                    runSpacing: 2,
                    children: [
                      for (final occurrence in occurrences.take(4))
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: CalendarColors.forReminder(
                              occurrence.reminder.id,
                            ).foreground(theme.brightness == Brightness.dark),
                            shape: BoxShape.circle,
                            border: selected
                                ? Border.all(color: colors.onPrimary)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthCellEvents(
    BuildContext context,
    List<CalendarOccurrence> occurrences, {
    required bool compact,
    required double eventAreaHeight,
    required bool selected,
  }) {
    final theme = Theme.of(context);
    if (occurrences.isEmpty) {
      return const SizedBox.expand();
    }
    final count = occurrences.length;
    if (count <= 3) {
      final allInitials = occurrences.every(
        (occurrence) => _monthlyReminderUsesInitials(occurrence.reminder),
      );
      if (allInitials) {
        return Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final occurrence in occurrences.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _buildMonthReminderIndicator(
                    context,
                    occurrence,
                    compact: compact,
                    eventAreaHeight: eventAreaHeight,
                    selected: selected,
                  ),
                ),
            ],
          ),
        );
      }
      return Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final occurrence in occurrences.take(3))
              Expanded(
                child: _buildMonthReminderIndicator(
                  context,
                  occurrence,
                  compact: compact,
                  eventAreaHeight: eventAreaHeight,
                  selected: selected,
                ),
              ),
          ],
        ),
      );
    }

    return Center(
      child: Text(
        '$count',
        key: ValueKey('calendar-month-event-count-$count'),
        maxLines: 1,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: compact || eventAreaHeight < 10 ? 7 : 9,
          height: 1,
          color: selected
              ? theme.colorScheme.onPrimary
              : theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildMonthReminderIndicator(
    BuildContext context,
    CalendarOccurrence occurrence, {
    required bool compact,
    required double eventAreaHeight,
    required bool selected,
  }) {
    final theme = Theme.of(context);
    final reminder = occurrence.reminder;
    final reminderColor = CalendarColors.forReminder(reminder.id)
        .foreground(theme.brightness == Brightness.dark);

    if (_monthlyReminderUsesInitials(reminder)) {
      final circleSize = compact
          ? 10.0
          : (eventAreaHeight * 0.30).clamp(16.0, 18.0).toDouble();
      return Center(
        child: Container(
          key: ValueKey('calendar-month-reminder-initials-${reminder.id}'),
          width: circleSize,
          height: circleSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: reminderColor,
            shape: BoxShape.circle,
            border: selected
                ? Border.all(color: theme.colorScheme.onPrimary, width: 1)
                : null,
          ),
          child: Text(
            _monthlyReminderInitials(reminder.title),
            maxLines: 1,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: reminderColor.computeLuminance() > 0.5
                  ? const Color(0xFF171717)
                  : Colors.white,
              fontSize: compact ? 5 : 7,
              height: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Container(
        width: double.infinity,
        height: eventAreaHeight.clamp(12.0, 18.0),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: reminderColor.withValues(
            alpha: theme.brightness == Brightness.dark ? 0.88 : 0.18,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          reminder.title,
          key: ValueKey('calendar-month-reminder-name-${reminder.id}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.left,
          style: theme.textTheme.labelSmall?.copyWith(
            color: selected
                ? theme.colorScheme.onPrimary
                : theme.brightness == Brightness.dark
                ? reminderColor.computeLuminance() > 0.5
                      ? const Color(0xFF171717)
                      : Colors.white
                : reminderColor,
            fontSize: compact || eventAreaHeight < 10 ? 7 : 9,
            height: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  bool _monthlyReminderUsesInitials(Reminder reminder) {
    final recurrence = reminder.recurrenceRule;
    if (recurrence.type == RecurrenceType.daily) {
      return true;
    }
    if (recurrence.type != RecurrenceType.weekly) {
      return false;
    }

    final weekdays = recurrence.weekdays.isNotEmpty
        ? recurrence.weekdays.toSet()
        : <int>{recurrence.dayOfWeek ?? reminder.dateTime.weekday};
    return weekdays.where((weekday) => weekday >= 1 && weekday <= 7).length >=
        3;
  }

  String _monthlyReminderInitials(String title) {
    final words = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) {
      return '?';
    }
    if (words.length == 1) {
      return _firstLetter(words.first);
    }
    return '${_firstLetter(words.first)}${_firstLetter(words.last)}';
  }

  String _firstLetter(String word) {
    if (word.runes.isEmpty) {
      return '';
    }
    return String.fromCharCode(word.runes.first).toUpperCase();
  }

  void _openDayDetails(DateTime date) {
    _selectDate(date);
    _selectViewMode(CalendarViewMode.day);
  }

  DateTime _weekStart(DateTime date) =>
      _dateOnly(date).subtract(Duration(days: date.weekday - DateTime.monday));

  Widget _buildEventRow(
    BuildContext context,
    CalendarOccurrence occurrence, {
    bool dense = false,
    int? durationMinutes,
    int lane = 0,
    int laneCount = 1,
  }) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final eventColor = CalendarColors.forReminder(occurrence.reminder.id);
    final recurrence = occurrence.reminder.recurrenceRule.type;
    final description = occurrence.reminder.description;
    final isAllDay = occurrence.reminder.isAllDay;
    final time = isAllDay
        ? 'All-day'
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(occurrence.dateTime),
            alwaysUse24HourFormat: true,
          );
    final effectiveDuration =
        durationMinutes ?? occurrence.reminder.durationMinutes;
    final durationHeight = isAllDay
        ? 56.0
        : (effectiveDuration / 60 * 48).clamp(48.0, 192.0).toDouble();
    final laneInset = laneCount > 1 ? lane * 4.0 : 0.0;
    final laneEndInset = laneCount > 1 ? (laneCount - lane - 1) * 4.0 : 0.0;
    return Padding(
      padding: EdgeInsets.only(
        left: laneInset,
        right: laneEndInset,
        bottom: dense ? 2 : 5,
      ),
      child: Material(
        key: ValueKey(
          'calendar-reminder-${occurrence.reminder.id}-${occurrence.dateTime.day}',
        ),
        color: eventColor.surface(dark),
        borderRadius: BorderRadius.circular(dense ? 4 : 7),
        child: InkWell(
          borderRadius: BorderRadius.circular(dense ? 4 : 7),
          onTap: () => _openEditReminder(occurrence.reminder),
          child: Container(
            constraints: BoxConstraints(minHeight: durationHeight),
            padding: EdgeInsets.fromLTRB(
              dense ? 4 : 7,
              dense ? 2 : 6,
              2,
              dense ? 2 : 6,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: dense ? 39 : 63,
                  child: Text(
                    time,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style:
                        (dense
                                ? theme.textTheme.labelSmall
                                : theme.textTheme.labelSmall)
                            ?.copyWith(
                              color: eventColor.foreground(dark),
                              fontSize: dense ? 9 : null,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                  ),
                ),
                if (!dense)
                  Container(
                    width: 3,
                    height: 31,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: eventColor.foreground(dark),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: '${occurrence.reminder.title}, $time',
                        child: Text(
                          occurrence.reminder.title,
                          maxLines: dense ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          style:
                              (dense
                                      ? theme.textTheme.labelSmall
                                      : theme.textTheme.bodyMedium)
                                  ?.copyWith(
                                    fontSize: dense ? 10 : null,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                      if (!dense &&
                          description != null &&
                          description.trim().isNotEmpty)
                        Text(
                          description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (recurrence != RecurrenceType.none)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: dense ? 1 : 3),
                    child: Semantics(
                      label: 'Repeats',
                      child: Icon(
                        Icons.repeat,
                        size: dense ? 10 : 15,
                        color: eventColor.foreground(dark),
                      ),
                    ),
                  ),
                if (occurrence.reminder.notificationMode ==
                    ReminderNotificationMode.alarmAndNotification)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: dense ? 1 : 3),
                    child: Semantics(
                      label: 'Alarm',
                      child: Icon(
                        Icons.alarm,
                        size: dense ? 10 : 15,
                        color: eventColor.foreground(dark),
                      ),
                    ),
                  ),
                if (!dense)
                  PopupMenuButton<String>(
                    tooltip: 'More actions for ${occurrence.reminder.title}',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    iconSize: 17,
                    onSelected: (action) {
                      if (action == 'edit') {
                        _openEditReminder(occurrence.reminder);
                      } else if (action == 'delete') {
                        _deleteReminder(occurrence.reminder);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Edit'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete_outline),
                          title: Text('Delete'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _YearPickerDialog extends StatefulWidget {
  const _YearPickerDialog({
    required this.selectedYear,
    required this.currentYear,
  });

  final int selectedYear;
  final int currentYear;

  static const firstYear = 1900;
  static const lastYear = 2100;

  @override
  State<_YearPickerDialog> createState() => _YearPickerDialogState();
}

class _YearPickerDialogState extends State<_YearPickerDialog> {
  static const _columnCount = 4;
  static const _rowExtent = 48.0;
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    final selectedIndex = widget.selectedYear - _YearPickerDialog.firstYear;
    _controller = ScrollController(
      initialScrollOffset: (selectedIndex ~/ _columnCount) * (_rowExtent + 4),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dialog(
      child: SizedBox(
        width: 340,
        height: 360,
        child: GridView.builder(
          key: const ValueKey('calendar-year-picker'),
          controller: _controller,
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _columnCount,
            mainAxisExtent: _rowExtent,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount:
              _YearPickerDialog.lastYear - _YearPickerDialog.firstYear + 1,
          itemBuilder: (context, index) {
            final year = _YearPickerDialog.firstYear + index;
            final selected = year == widget.selectedYear;
            final isCurrent = year == widget.currentYear;
            return Semantics(
              key: ValueKey('calendar-year-option-$year'),
              button: true,
              selected: selected,
              label: '$year',
              child: Material(
                color: selected ? scheme.primaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).pop(year),
                  child: Center(
                    child: Text(
                      '$year',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: selected
                            ? scheme.onPrimaryContainer
                            : isCurrent
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontWeight: selected || isCurrent
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
