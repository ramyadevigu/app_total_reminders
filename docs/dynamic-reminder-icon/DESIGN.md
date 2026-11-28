# Dynamic Reminder Icon Design

## Objective

Create a reusable icon component that preserves the approved Total Reminders calendar artwork and adds the current local day number and abbreviated month inside the empty calendar area.

The component is not a redesign of the existing icon. The clock, calendar outline, binding rings, proportions, and PNG pixels must remain unchanged.

## Approved References

| Asset | Size | Theme |
|---|---:|---|
| `assets/images/Light Background.png` | 539x464 | Light |
| `assets/images/Dark Background.png` | 539x464 | Dark |

Both PNG files use the same clock geometry:

| Element | Source viewBox bounds |
|---|---|
| Clock component | x=269 to 532, y=194 to 456 |
| Left binding ring | x=94 to 165, y=0 to 114 |
| Right binding ring | x=330 to 401, y=0 to 114 |
| Icon canvas | x=0 to 539, y=0 to 464 |

The text-safe lower-left region is:

- x=55 to 268;
- y=170 to 377.

This region must have at least 1px of source-coordinate separation from the clock component.

## Layout Contract

The implementation uses a fixed 539x464 viewBox and overlays only the day and month.

Recommended starting geometry:

| Element | Source value |
|---|---|
| Day horizontal position | center x=160 |
| Day baseline | y=260 |
| Day font weight | Bold |
| Day font size | 112px source |
| Month horizontal position | center x=160 |
| Month baseline | y=360 |
| Month font weight | Bold |
| Month font size | 38px source |
| Month format | JAN, FEB, MAR, APR, MAY, JUN, JUL, AUG, SEP, OCT, NOV, DEC |

The final exact geometry is pending visual approval, especially for single-digit and double-digit dates.

### Date Fit

| Date | Source design target |
|---|---:|
| 1 | approximately 49px wide |
| 28 | approximately 106px wide |
| 31 | approximately 92px wide |
| NOV | approximately 70px wide |

The same fixed text anchors must be used for 1 and 31. The text must never be right-aligned or allowed to change the month baseline based on the day width.

Add an extra 18 percent glyph-height gap between bitmap cells and characters. This increases visual breathing room while keeping the date and month inside the lower-left safe rect.

## Responsive Contract

The icon preserves the original 539/464 aspect ratio at every supported size.

Minimum intended display width:

- 128dp;
- 128dp is approximately 24dp tall for the day and 8dp tall for the month when using the recommended source type sizes.

The widget must not be placed in the existing 22dp bottom-navigation icon slot or 24dp drawer-leading icon slot.

Existing navigation icons must remain unchanged:

- `MainNavigationTab.calendar` remains in `lib/app/main_navigation.dart`;
- drawer Calendar remains in `lib/widgets/app_navigation_drawer.dart`.

The 128dp minimum is a readability requirement, not a permission to replace navigation artwork.

## Theme Contract

The PNG base is theme-selected:

| Effective brightness | PNG |
|---|---|
| Light | `assets/images/Light Background.png` |
| Dark | `assets/images/Dark Background.png` |

Text contrast follows the active asset:

| Effective brightness | Text color |
|---|---|
| Light | `#202020` dark neutral |
| Dark | `#F2F2F2` light neutral |

The selected text color must pass visual contrast goldens against both PNG interiors.

## Date Contract

The date must come from device-local time:

- use `DateTime.now()` or an injected clock returning `DateTime.now` in tests;
- do not convert the displayed date to UTC;
- display day with a leading zero for single-digit dates;
- format month as an uppercase three-letter English abbreviation;
- do not hardcode dates or months.

## Refresh Contract

The widget refreshes on:

1. initial build;
2. local midnight;
3. app resume;
4. effective platform theme or brightness change.

The midnight Timer is scheduled only until the next local midnight. It must not use a fixed 24-hour duration. The duration is calculated from the current local `DateTime` to `DateTime(year, month, day + 1)`.

When the app resumes:

- cancel and replace the midnight Timer;
- read the local date again;
- refresh only if the date changed or the current timer is stale.

When the widget is disposed:

- remove the lifecycle observer;
- cancel the Timer.

## Accessibility

The full icon has one semantic label:

- `Calendar, 28 November`;
- `Calendar, 1 January`;
- `Calendar, 31 December`.

The PNG and text layers must be excluded from separate screen-reader announcements.

The widget remains a decorative or informative element depending on its future host. At minimum:

- parent interactive controls keep a 44dp minimum tap target;
- text/asset information is exposed through the semantic label;
- no information depends on color alone.

## State Contract

| State | User-visible behavior |
|---|---|
| Loading | Reserve the exact aspect-ratio box; do not shift surrounding layout |
| Success | Show exact PNG and current day/month |
| Asset error | Fall back to the existing icon at the host boundary; do not show partial text |
| Text renderer error | Show the unchanged PNG only or the host's existing Calendar icon |
| Midnight success | Replace only day/month; no loading state or visual jump |
| Midnight failure | Keep the last valid date and retry on app resume |
| Theme change | Switch the PNG and text contrast immediately |
| Partial date | Never show a day without a month or a month without a day |

## Text Rendering Decision

Dynamic text is rendered with a dependency-free Flutter `CustomPainter` using a fixed 5x7 vector glyph set.

This is preferable to an SVG text package because:

- the exact PNG remains unchanged;
- no package is required;
- the glyphs are deterministic across platforms;
- day and month text cannot fail from missing system fonts;
- the date remains readable at the 128dp minimum display size.

The PNG and vector glyph set are both source-viewBox-scaled to 539x464, so text remains aligned without changing icon proportions.

## What Must Not Change

- PNG files or pixels;
- clock position or hands;
- calendar outline;
- binding rings;
- calendar view logic;
- reminder model or recurrence logic;
- notification scheduling;
- existing navigation icons;
- Android launcher resources;
- iOS app-icon resources.
