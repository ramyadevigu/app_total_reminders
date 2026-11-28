# Dynamic Reminder Icon Implementation

## Status

Implemented. This document records the implementation that follows the approved visual contract.

## Recommended Scope

Implement one standalone widget:

- file: `lib/widgets/dynamic_reminder_icon.dart`;
- public type: `DynamicReminderIcon`;
- no navigation integration;
- no native launcher integration;
- no service or data-model addition;
- no duplicate theme system.

## Public API

Recommended constructor:

```dart
const DynamicReminderIcon({
  super.key,
  this.size = 128,
  this.clock = DateTime.now,
});

final double size;
final DateTime Function() clock;
```

Implementation rules:

- `size` is the widget width.
- the widget internally uses the 539/464 aspect ratio;
- `size` must be at least 128dp in the intended host;
- the constructor remains testable through `clock`;
- asset paths remain private constants.

## File Changes

| File | Change |
|---|---|
| `pubspec.yaml` | Register both PNG assets |
| `lib/widgets/dynamic_reminder_icon.dart` | Add the standalone widget, date helpers, timer, lifecycle observer, theme selection, and Semantics |
| `test/dynamic_reminder_icon_test.dart` | Add unit, widget, lifecycle, theme, accessibility, and asset tests |
| `test/goldens/dynamic_reminder_icon_*.png` | Add visual baselines |

The following files must not change:

- `lib/app/main_navigation.dart`
- `lib/widgets/app_navigation_drawer.dart`
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/res/**`
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/**`
- reminder, calendar, recurrence, and notification files.

## Asset Integration

Register:

```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/sounds/ding.mp3
    - assets/images/Light Background.png
    - assets/images/Dark Background.png
```

Load the asset in a way that preserves the PNG:

```dart
Image.asset(
  assetPath,
  fit: BoxFit.contain,
  filterQuality: FilterQuality.medium,
);
```

Do not:

- crop the PNG;
- recolor the PNG;
- scale it non-uniformly;
- replace it with a generated icon;
- redraw the calendar, rings, or clock.

## Component Structure

Use one `StatefulWidget`:

- `initState` reads the clock and schedules the midnight Timer;
- `didChangeAppLifecycleState(resumed)` refreshes and reschedules;
- `didChangePlatformBrightness` rebuilds through `Theme.of(context)`;
- `dispose` removes the observer and cancels the Timer;
- `build` selects the PNG and generates the text overlay.

The pure date formatting helpers can be private functions or top-level testable helpers. Do not create a global date service or icon controller for one widget.

## Date Formatting

Use fixed month names:

```text
JAN FEB MAR APR MAY JUN JUL AUG SEP OCT NOV DEC
```

Examples:

| Device date | Day | Month |
|---|---|---|
| 2026-01-01 | 1 | JAN |
| 2026-11-28 | 28 | NOV |
| 2026-12-31 | 31 | DEC |

Do not use `toUtc()` or format a UTC copy of the date.

## Midnight Scheduling

Pseudo-flow:

```text
now = clock()
midnight = DateTime(now.year, now.month, now.day + 1)
duration = midnight.difference(now)
timer?.cancel()
timer = Timer(duration, refreshAtMidnight)
```

`refreshAtMidnight` must:

1. verify `mounted`;
2. read `clock()` again;
3. set the day and month state;
4. schedule the next local midnight.

Do not use a fixed `Duration(hours: 24)`, because DST can change the real elapsed duration.

## Foreground and Background Handling

The widget registers `WidgetsBindingObserver`.

On `resumed`:

1. cancel the existing Timer;
2. read the local date;
3. refresh the state;
4. schedule another next-midnight Timer.

This handles device sleep, app suspension, and clock/time-zone changes after the app resumes.

If the app process terminated before midnight, its next init reads `DateTime.now()` and schedules the next midnight correctly.

The app does not need a native alarm or background callback to update this widget; the widget only updates while Flutter is running and on its next resume.

## Text Rendering

Use a fixed 5x7 vector glyph renderer inside `CustomPainter`:

- fixed 539/464 coordinate system;
- fixed source text anchors;
- no external font package;
- no SVG package dependency;
- one bitmap pattern per digit and supported month letter;
- text color `#202020` for Light mode and `#F2F2F2` for Dark mode.

The day is drawn with 104px source height. The month is drawn with 38px source height below it.
Use an 18 percent glyph-height inter-cell/inter-character gap for a looser, more readable stack.

This implementation avoids font fallback variability and the unsupported SVG `<text>` behavior observed during golden validation.

## Theme Integration

Use:

```dart
final brightness = Theme.of(context).brightness;
```

Asset selection:

- `Brightness.light` -> Light PNG;
- `Brightness.dark` -> Dark PNG;
- system mode follows `Theme.of(context).brightness` through `MaterialApp`.

Text contrast must be fixed and golden-tested or derived from an explicit icon-specific theme role. Do not scatter arbitrary colors through navigation or widget call sites.

## Proportions and Position

Use `AspectRatio(aspectRatio: 539 / 464)` and avoid a fixed height or width that distorts the reference.

Recommended text geometry:

- viewBox: `0 0 539 464`;
- day: center x=160, baseline y=260, 112px bold;
- month: center x=160, baseline y=360, 38px bold;
- all text within x=55 to 268 and y=170 to 377;
- no text within the clock component x=269 to 532 and y=194 to 456.

Before implementation, approve exact font metrics and contrast by golden test.

## Accessibility

Wrap the icon in one `Semantics` label:

- day-only string is not exposed separately;
- PNG and text layers use `ExcludeSemantics`;
- the parent Semantics label includes both day and full month;
- no color-only distinction is used.

Example:

```text
Calendar, 28 November
```

## Testing

Run:

```text
flutter test test/dynamic_reminder_icon_test.dart
flutter test test/theme_system_test.dart
flutter test
flutter analyze
```

### Unit and Widget Tests

Add tests for:

- 2026-01-01 -> 1/JAN;
- 2026-11-28 -> 28/NOV;
- 2026-12-31 -> 31/DEC;
- month/year rollover;
- local next-midnight duration;
- light and dark asset selection;
- system brightness changes;
- app resume refresh;
- Timer disposal;
- Semantics labels;
- exact PNG byte hash;
- text outside the clock bounding box;
- 128dp and 256dp aspect ratio.

### Golden Tests

Baseline:

- Light PNG, 1/JAN;
- Light PNG, 28/NOV;
- Light PNG, 31/DEC;
- Dark PNG, 1/JAN;
- Dark PNG, 28/NOV;
- Dark PNG, 31/DEC;
- 128dp and 256dp display widths.

A golden test failure is a real implementation failure. Do not replace visual baseline files or relax a tolerance without a documented design/renderer change.

## Acceptance Criteria

1. Both PNG assets remain byte-identical to the approved references.
2. The widget uses only the local `DateTime.now()` value or an injected equivalent clock.
3. Visual day output is zero-padded to two digits (01-31); month output is a fixed uppercase three-letter abbreviation.
4. The text stack remains inside the lower-left safe region and never overlaps the clock or binding rings.
5. The widget refreshes on midnight and app resume.
6. Light and Dark asset selection follows effective theme brightness.
7. Existing bottom-navigation and drawer Calendar icons remain unchanged.
8. No Android, iOS, notification, reminder, recurrence, or calendar code changes are made.
9. The widget preserves 539/464 aspect ratio at 128dp and larger widths.
10. Unit, widget, theme, golden, `flutter test`, and `flutter analyze` checks pass.

## Validation

- `flutter analyze`: passed with no issues.
- `flutter test test/dynamic_reminder_icon_test.dart`: 10 tests passed.
- `flutter test`: 259 tests passed.
- Golden baselines:
  - `test/goldens/dynamic_reminder_icon_light_128_28_NOV.png`
  - `test/goldens/dynamic_reminder_icon_dark_128_31_DEC.png`

## Rollback

If implementation fails or is visually rejected:

1. remove `lib/widgets/dynamic_reminder_icon.dart`;
2. remove `test/dynamic_reminder_icon_test.dart`;
3. remove golden baselines;
4. remove the two asset registrations;
5. leave navigation, native icons, notification icons, calendar, reminder, and theme code unchanged.
