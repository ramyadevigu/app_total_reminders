import 'package:flutter/material.dart';

import '../../widgets/app_navigation_drawer.dart';
import '../../widgets/fade_indexed_stack.dart';
import '../reminders/reminders_screen.dart';
import 'stopwatch_screen.dart';
import 'timer_screen.dart';

enum TimeFeature {
  alarm,
  timer,
  stopwatch,
}

class TimeScreen extends StatefulWidget {
  const TimeScreen({
    super.key,
    required this.appMenu,
    required this.navigationDrawer,
    this.initialFeature = TimeFeature.alarm,
    this.onFeatureChanged,
    this.onTimerFinished,
  });

  final Widget appMenu;
  final Widget navigationDrawer;
  final TimeFeature initialFeature;
  final ValueChanged<TimeFeature>? onFeatureChanged;
  final Future<void> Function(String timerLabel)? onTimerFinished;

  @override
  State<TimeScreen> createState() => TimeScreenState();
}

class TimeScreenState extends State<TimeScreen> {
  late TimeFeature _feature = widget.initialFeature;
  final Set<TimeFeature> _visitedFeatures = {
    TimeFeature.alarm,
  };

  @override
  void didUpdateWidget(covariant TimeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFeature != widget.initialFeature &&
        _feature != widget.initialFeature) {
      setState(() {
        _visitedFeatures.add(widget.initialFeature);
        _feature = widget.initialFeature;
      });
    }
  }

  void selectFeature(TimeFeature feature) {
    if (_feature == feature) {
      return;
    }
    setState(() {
      _visitedFeatures.add(feature);
      _feature = feature;
    });
    widget.onFeatureChanged?.call(feature);
  }

  @override
  Widget build(BuildContext context) {
    final index = TimeFeature.values.indexOf(_feature);
    return Scaffold(
      drawer: widget.navigationDrawer,
      appBar: AppBar(
        title: const Text('Time'),
        leading: const AppNavigationMenuButton(),
        actions: [widget.appMenu],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SegmentedButton<TimeFeature>(
              key: const ValueKey('time-feature-selector'),
              segments: const [
                ButtonSegment<TimeFeature>(
                  value: TimeFeature.alarm,
                  label: Text('Alarm'),
                  icon: Icon(Icons.notifications_none_rounded),
                ),
                ButtonSegment<TimeFeature>(
                  value: TimeFeature.timer,
                  label: Text('Timer'),
                  icon: Icon(Icons.hourglass_bottom_outlined),
                ),
                ButtonSegment<TimeFeature>(
                  value: TimeFeature.stopwatch,
                  label: Text('Stopwatch'),
                  icon: Icon(Icons.av_timer_outlined),
                ),
              ],
              selected: {_feature},
              onSelectionChanged: (selection) {
                selectFeature(selection.first);
              },
            ),
          ),
          Expanded(
            child: FadeIndexedStack(
              index: index,
              children: [
                for (var feature in TimeFeature.values) _buildFeature(feature),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeature(TimeFeature feature) {
    if (!_visitedFeatures.contains(feature)) {
      return const SizedBox.shrink();
    }

    final screen = switch (feature) {
      TimeFeature.alarm => RemindersScreen(
        key: const ValueKey('time-alarm-screen'),
        title: 'Alarms',
        appMenu: null,
        navigationDrawer: null,
        useInternalNavigationDrawer: false,
        showAppBar: false,
      ),
      TimeFeature.timer => TimerScreen(
        key: const ValueKey('time-timer-screen'),
        appMenu: const SizedBox.shrink(),
        navigationDrawer: null,
        useInternalNavigationDrawer: false,
        showAppBar: false,
        onTimerFinished: widget.onTimerFinished,
      ),
      TimeFeature.stopwatch => StopwatchScreen(
        key: const ValueKey('time-stopwatch-screen'),
        appMenu: const SizedBox.shrink(),
        navigationDrawer: null,
        useInternalNavigationDrawer: false,
        showAppBar: false,
      ),
    };

    return TickerMode(
      enabled: _feature == feature,
      child: screen,
    );
  }
}
