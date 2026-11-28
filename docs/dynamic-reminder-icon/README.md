# Dynamic Reminder Icon

This folder documents the design and implementation of the Total Reminders dynamic calendar icon.

## Documents

- [Design](./DESIGN.md): visual contract, asset handling, layout, theme, accessibility, and lifecycle behavior.
- [Implementation](./IMPLEMENTATION.md): file-level implementation plan, component API, state flow, tests, rollback, and acceptance criteria.

## Status

This feature is implemented as a standalone reusable widget. It is not mounted in the bottom-navigation or drawer surfaces.

The reviewed implementation scope is:

- one standalone reusable Flutter widget;
- the original 539x464 PNG artwork remains unchanged;
- no Android launcher, iOS alternate icon, notification icon, bottom-navigation, or drawer changes;
- no global clock service or second theme system;
- a minimum intended display width of 128dp.

## Remaining Design Decisions

The implementation geometry is documented, and text contrast is resolved:

1. exact day and month coordinates and font sizes are documented;
2. Light mode uses dark text, while Dark mode uses light text.

## Reference Assets

- `assets/images/Light Background.png`
- `assets/images/Dark Background.png`

## Primary Existing References

- `lib/app/main_navigation.dart`
- `lib/widgets/app_navigation_drawer.dart`
- `lib/theme/app_theme.dart`
- `lib/theme/theme_preference_store.dart`
- `pubspec.yaml`
