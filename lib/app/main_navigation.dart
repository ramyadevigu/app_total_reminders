import 'package:flutter/material.dart';

import '../theme/app_design_tokens.dart';

enum MainNavigationTab {
  calendar,
  myDay,
  notes,
  time,
}

extension MainNavigationTabDetails on MainNavigationTab {
  String get label => switch (this) {
    MainNavigationTab.calendar => 'Calendar',
    MainNavigationTab.myDay => 'My Day',
    MainNavigationTab.notes => 'Notes',
    MainNavigationTab.time => 'Time',
  };

  IconData get icon => switch (this) {
    MainNavigationTab.calendar => Icons.calendar_month_outlined,
    MainNavigationTab.myDay => Icons.wb_sunny_outlined,
    MainNavigationTab.notes => Icons.sticky_note_2_outlined,
    MainNavigationTab.time => Icons.schedule_outlined,
  };

  IconData get selectedIcon => switch (this) {
    MainNavigationTab.calendar => Icons.calendar_month,
    MainNavigationTab.myDay => Icons.wb_sunny,
    MainNavigationTab.notes => Icons.sticky_note_2,
    MainNavigationTab.time => Icons.schedule,
  };

  Key get navigationKey => switch (this) {
    MainNavigationTab.calendar => const ValueKey('nav-calendar'),
    MainNavigationTab.myDay => const ValueKey('nav-my-day'),
    MainNavigationTab.notes => const ValueKey('nav-notes'),
    MainNavigationTab.time => const ValueKey('nav-time'),
  };
}

class MainNavigationBar extends StatelessWidget {
  const MainNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final duration = AppMotion.resolve(context, AppMotion.component);

    return SafeArea(
      top: false,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.55),
            ),
          ),
        ),
        child: SizedBox(
          height: 76,
          child: Row(
            children: [
              for (var index = 0;
                  index < MainNavigationTab.values.length;
                  index++)
                Expanded(
                  child: _MainNavigationDestination(
                    tab: MainNavigationTab.values[index],
                    selected: selectedIndex == index,
                    duration: duration,
                    onTap: () => onDestinationSelected(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MainNavigationDestination extends StatelessWidget {
  const _MainNavigationDestination({
    required this.tab,
    required this.selected,
    required this.duration,
    required this.onTap,
  });

  final MainNavigationTab tab;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final foreground = selected
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: InkWell(
        key: tab.navigationKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: duration,
                curve: AppMotion.standard,
                width: selected ? 64 : 48,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? colorScheme.primary.withValues(
                          alpha:
                              theme.brightness == Brightness.light
                                  ? 0.12
                                  : 0.2,
                        )
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.compactCard),
                ),
                child: AnimatedScale(
                  scale: selected ? 1 : 0.9,
                  duration: duration,
                  curve: AppMotion.standard,
                  child: AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: AppMotion.enter,
                    switchOutCurve: AppMotion.enter,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.82, end: 1).animate(
                          animation,
                        ),
                        child: child,
                      ),
                    ),
                    child: Icon(
                      selected ? tab.selectedIcon : tab.icon,
                      key: ValueKey('${tab.name}-${selected ? 'selected' : 'idle'}'),
                      size: 22,
                      color: foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              AnimatedSlide(
                offset: selected ? Offset.zero : const Offset(0, 0.12),
                duration: duration,
                curve: AppMotion.enter,
                child: AnimatedDefaultTextStyle(
                  duration: duration,
                  curve: AppMotion.standard,
                  style: theme.textTheme.labelMedium!.copyWith(
                    fontSize: 11,
                    height: 1,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w500,
                    letterSpacing: 0.1,
                    color: foreground,
                  ),
                  child: Text(tab.label),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
