# Total Reminders - Feature Documentation

Version 1.0.0 (build 1)

This document describes the functionality and features of the Total Reminders Flutter app, screen by screen. It is written from the app source code, so labels and behavior match the current build. Where a feature is partial or planned, this is stated in the [Known limitations](#known-limitations) section.

## Contents

1. [Overview](#overview)
2. [Getting started and account](#getting-started-and-account)
3. [Navigation](#navigation)
4. [Reminders](#reminders)
5. [Alarms and notifications](#alarms-and-notifications)
6. [My Day](#my-day)
7. [Calendar](#calendar)
8. [Notes](#notes)
9. [Timers](#timers)
10. [Stopwatch](#stopwatch)
11. [Settings](#settings)
12. [Google Drive backup](#google-drive-backup)
13. [Data storage](#data-storage)
14. [Glossary](#glossary)
15. [Known limitations](#known-limitations)

---

## Overview

Total Reminders is a local-first personal productivity app. It combines:

- Reminders and alarms with recurrence and snooze
- A day planner (My Day)
- A calendar that shows reminders and events
- Notes, notebooks, and a kanban board
- Timers and a stopwatch
- Settings for appearance, notifications, alarms, and sounds
- Optional Google sign-in with Google Drive backup

Data is stored on the device first. Google sign-in is used for the profile and for backup to Google Drive.

The main screens are reached from a bottom navigation bar and a navigation drawer. See [Navigation](#navigation).

---

## Getting started and account

### Login screen

- Title area with the app name and a "Continue with Google" button.
- Signing in is optional for using the core features. Local data works without an account.

### Profile screen

- Shows the signed-in account's display name and profile picture.
- Opens "Profile & Personal Settings", where the display name can be edited. The profile picture is stored on the device only and is not included in backups.
- "Sign Out" ends the Google session.

### Google account section

- Appears in the profile and backup areas. It shows the connected account and its sign-in state.

---

## Navigation

### Bottom navigation bar

The main shell has five tabs:

| Tab | Purpose |
| --- | --- |
| Calendar | Month, week, day, and list views of events and reminders |
| Notes | Notes, archive, deleted notes, and notebooks |
| Alarms | Reminder list (alarms and notifications) |
| Stopwatch | Stopwatch with laps |
| Timer | Saved countdown timers |

### Navigation drawer

Opened from the menu icon. It lists these destinations:

- Profile
- Search
- My Day
- Calendar
- Notes
- Alarms (the reminders screen)
- Stopwatch
- Timer
- Settings

Notes also has its own drawer with All notes, Archive, Deleted, Help, and label filters.

### Overflow menu

The app menu contains:

- **Settings**
- **Help**: a short summary of the app. It states that Notes keeps ideas, with Archive and Deleted filters.

---

## Reminders

Reminders are the core data item. Each reminder is a title, a date and time, and optional settings. Reminders are shown in the Alarms list, on the Calendar, and in My Day.

### Reminder fields

| Field | Description | Default |
| --- | --- | --- |
| Title | Required name of the reminder | none |
| Description | Optional text, found under "More Options" | empty |
| Date and time | When the reminder fires | none |
| Enabled | Turns the reminder on or off | on |
| Completed | Marks the reminder as done | off |
| Alert mode | Alarm + Notification, or Notification only | from Settings |
| Repeat | Recurrence rule (see below) | None |
| Snooze duration | Minutes to delay when snoozed | 15 minutes |
| Sound | Ringtone or notification sound | Default |
| Vibration | Vibrate when the reminder fires | on |
| All-day | Renders the reminder outside timed slots | off |
| Duration | Timed reminder duration in minutes | 60 minutes |
| All-day end date | Exclusive end date for a multi-day all-day reminder | unset |
| Timezone | Explicit timezone identifier when present | unset |

### Alert modes

- **Alarm + Notification**: rings like an alarm full-screen and also posts a notification.
- **Notification only**: posts a notification without the alarm screen.

The default for new reminders comes from the "Default notification mode" setting.

### Repeat (recurrence)

Recurrence types:

- None (one time)
- Daily
- Weekly
- Monthly
- Yearly

The Repeat editor offers presets and a custom rule:

- **Every** and **Unit**: an interval from 1 to 999, in Days, Weeks, Months, or Years.
- **Ends**: Never, or On date (an end date for the series).
- Weekly rules can select weekdays.
- Monthly rules can select a day of the month. Yearly rules can select a month and day.

### Snooze

- Snooze delays the reminder by the chosen duration.
- Presets are offered, plus **Custom** with Minutes or Hours.
- The snooze duration can be set per reminder, and the default comes from the Alarms snooze setting.

### Sound and vibration

- Sound picks the reminder's ringtone. Default ringtone comes from Settings.
- Vibration toggles vibration for that reminder.
- Alert style controls how the reminder is presented.

### Creating, editing, deleting

- Add reminder opens the editor. It can also open for a selected calendar date. The calendar's add button creates a reminder on the selected date.
- Editing keeps the reminder's id, so its notification schedule is updated, not duplicated.
- Deleting asks for confirmation on the calendar. Deletions can be undone from the snackbar on that screen.

### Completion and enable state

- A reminder can be marked completed. Completed reminders move to the Completed section in My Day.
- A disabled reminder stays in the list but does not schedule notifications or alarms.

---

## Alarms and notifications

### Scheduling

- Each enabled reminder schedules a local notification (and an alarm, when the alert mode is Alarm + Notification).
- Recurring reminders schedule the next occurrence through the recurrence logic. Startup reconciliation re-checks scheduled reminders so that the schedule matches the stored data.
- Time zones are handled with the device time zone.

### Notification channel

- Reminder notifications use the channel named **Reminders**.
- Notification actions:
  - **Snooze**: delays the reminder by its snooze duration.
  - **Dismiss**: closes the notification.

### Alarm ringing screen

- Full-screen screen shown when an alarm fires.
- **Stop**: stops the alarm and completes this occurrence.
- **Snooze**: delays the alarm and shows the snooze duration.

### Permissions

- The app may ask for notification permission. Exact-alarm permission is needed for timed alarms on Android. Device-specific permission state is not backed up.

---

## My Day

My Day is a daily planner built from reminders and tasks. It answers "what do I do today".

### Views

- **Grid**: cards in a grid.
- **Board**: columns by status.

### Sections

- **Today**: items scheduled for today.
- **Overdue**: items whose time has passed and are not completed.
- **Completed**: items marked done.

### Status

Each item has one of three statuses:

- Not started
- In progress
- Completed

### Priority

- High, Normal, Low, or clear (no priority).

### Carry-over

- **Move to today** brings an overdue item into Today.

### Greeting

- The header greets the user by time of day (morning, afternoon, evening).

### Persistence

- Completed occurrences, task order, priorities, and in-progress state are stored on the device and included in backup.

---

## Calendar

The Calendar shows reminders and events on a timeline.

### Views

The calendar view mode is one of:

- **Schedule**: chronological date-grouped agenda with no fixed month-grid split. Legacy "List" preferences migrate to Schedule.
- **Year**: twelve months at a glance.
- **Month**: month grid with item markers.
- **Week**: seven-day timeline.
- **3 Days**: three-day timeline.
- **Day**: single-day timeline.

Schedule uses a fixed date rail and scrollable reminder cards. Day, 3 Day, and Week use the shared hourly timeline grid:

- All-day reminders appear in a separate top band.
- Timed reminders use their actual start position and duration height.
- Overlapping timed reminders use separate horizontal lanes.
- The current-time marker appears on today's date.
- 24-hour labels and quarter-hour grid lines remain readable in compact layouts.
- View changes use directional fade/slide, period swipes follow the finger and spring back, and the FAB has press-scale feedback.

The default view is set in Settings under "Calendar".

### Navigation

- Move between periods with the calendar's date navigation.
- **Go to Today** returns to the current date.
- Tapping a date selects it. The selected date drives the add button.

### Countdown and upcoming events

- A panel lists upcoming events and shows a countdown to the next one.

### Adding and deleting

- The floating action button adds a reminder for the selected date.
- Deleting an item asks for confirmation. A snackbar offers Undo.

---

## Notes

The Notes area has a list of notes, filters, a rich editor, and notebooks.

### Destinations

- **All notes**
- **Archive**: archived notes.
- **Deleted**: deleted notes. Empty state: "Deleted notes will appear here."

### Filters and sorting

- Custom labels can be added and used as filters.
- Sort options include **Recommended** and **Recently updated**.
- Layout toggles between grid and list.
- Search finds notes by text.

### Quick create

The create menu offers:

- Image
- Drawing
- Audio
- List
- Text note

### Note cards

- Pinned notes are shown first. Pinning is toggled from the card or the editor.
- Each note has a color. Colors are chosen from the note color set.

### Rich note editor

- Built on the Quill rich text editor.
- Text formatting: bold, italic, underline, and lists.
- Attachments and embeds for image, audio, drawing, and table.
- **Insert template** offers three templates:
  - **Meeting notes**: Agenda, Notes, Action items.
  - **Project brief**: Goals, Key milestones, Next steps.
  - **Daily journal**: Today, What went well, Tomorrow.
- Labels are entered as comma-separated tags.
- Toolbar buttons:
  - Pin or unpin (tooltip "Pin note" / "Unpin note")
  - Archive or unarchive
  - More actions
- Some More actions are placeholders. Help and feedback shows "Help and feedback are not available here yet."

### Notebooks

- A notebook groups notes. Each notebook has its own views:
  - **Notes**: the notes in the notebook.
  - **List**: list view.
  - **Kanban**: board with columns To Do, In Progress, Done.
- Notes in a kanban board carry a status and a priority (low, medium, high).

---

## Timers

The Timer tab manages saved countdown timers.

- Create a timer with Hours, Minutes, and Seconds.
- Optional label for the timer.
- Controls: **Start**, **Pause**, **Restart**, **Stop**, and **Delete**.
- When a timer reaches zero it shows a "Finished" state.

---

## Stopwatch

The Stopwatch tab measures elapsed time.

- **Start**, **Pause**, and **Lap**.
- Lap list shows each split. The fastest and slowest splits are marked **Fastest** and **Slowest**.
- **Reset** asks for confirmation before clearing laps and time.

---

## Settings

Settings is grouped into sections.

### Appearance

- **Theme System**, **Light**, or **Dark**.
- **Color theme** presets.
- Custom accent color, chosen with a color wheel or a HEX value.

### Calendar

- **Default calendar view**: one of the views listed in [Calendar](#calendar).

### Notifications

- **Default notification mode**: Alarm + Notification or Notification only.
- **Default ringtone**.
- **Vibration** on or off.

### Alarms

- **Snooze duration**: default snooze length for new reminders.

### Sounds

- **Interface sounds**: enables or disables interface sounds. This setting is included in backup.

### Account and backup

- Entry points to the profile and Google Drive backup. See [Google Drive backup](#google-drive-backup).

---

## Google Drive backup

Backup stores app data in the Google Drive application data folder (drive.appdata scope). The folder is private to this app.

### Actions

- **Connect**: connects a Google account for backup.
- **Back up now**: uploads the current snapshot.
- **Automatic backup**: uploads when the app goes to the background.
- **Restore data**: downloads the remote snapshot and applies it.

### Conflict handling

When local and remote data differ, a conflict dialog offers:

- **Keep remote**: replace local data with the backup.
- **Replace**: replace the backup with local data.

### What is backed up

Only these items are captured:

- Notes (`smarana_notes_v1`)
- Notebook and workspace data (`smarana_note_workspace_v1`)
- My Day completed occurrences, task order, priorities, and in-progress state
- Interface sounds setting (`ui_sounds_enabled_v1`)
- Profile display name (keys with the `appProfileName_` prefix)

### What is not backed up

- Device-specific state such as notification ids
- Exact-alarm permission state
- The profile picture file path
- Backup bookkeeping

---

## Data storage

- Data is stored locally on the device first. The app works offline.
- Reminders, notes, My Day state, and settings are persisted on the device.
- Google Drive stores only the backup snapshot, in the app's private folder.
- Reminder storage uses one serialized write path so that changes are not overwritten by concurrent operations in the same isolate.

---

## Glossary

- **Alarm**: a reminder that rings full-screen at its time.
- **Notification**: a system notification posted at the reminder time.
- **Recurrence rule**: the repeat pattern for a reminder (type, interval, weekdays, day, month, end date).
- **Snooze**: delay a reminder by a set duration.
- **My Day**: the daily planner view of tasks by section and status.
- **Notebook**: a group of notes with its own views (Notes, List, Kanban).
- **Kanban**: a board with status columns.
- **Archive**: notes hidden from All notes but kept.
- **Deleted**: notes that were deleted, shown in their own filter.
- **Backup snapshot**: the set of whitelisted data uploaded to Google Drive.

---

## Known limitations

These items are open in the project's TODO list or are stated in the app itself:

- **Malformed reminder data**: if the stored reminder JSON is corrupt, the reader returns an empty list. This can hide reminders. A visible recovery path is planned, not implemented.
- **Cross-isolate scheduling**: startup reconciliation and background callbacks run in different isolates. The app serializes operations within one isolate only, so a stale snapshot is possible in rare cases. This is planned work.
- **Budget Planner**: planned for a later phase. It requires product decisions before implementation.
- **Help and feedback** in the rich note editor is not available yet.

This document reflects the app source as read. Features that depend on platform permissions or on Google account state may behave differently on specific devices.
