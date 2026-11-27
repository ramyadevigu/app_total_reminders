import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A portable copy of the user's app data, stored as JSON on Google Drive.
///
/// Only keys in [backupKeys] and [backupKeyPrefixes] are captured. Device
/// specific state such as notification IDs, exact-alarm permission, the
/// profile avatar path and backup bookkeeping is intentionally excluded.
class BackupSnapshot {
  const BackupSnapshot({required this.createdAt, required this.data});

  static const format = 'total_reminders_backup';
  static const version = 1;

  static const backupKeys = <String>{
    'reminders',
    'smarana_notes_v1',
    'smarana_note_workspace_v1',
    'my_day_tasks_v1',
    'my_day_completed_occurrences_v1',
    'my_day_task_order_v1',
    'my_day_task_priorities_v1',
    'my_day_in_progress_v1',
    'ui_sounds_enabled_v1',
    'savedTimers',
    'stopwatchState',
    'themeMode',
    'colorTheme',
    'defaultReminderNotificationMode',
    'defaultReminderSoundUri',
    'defaultReminderSoundName',
    'defaultReminderSnoozeDuration',
    'defaultReminderVibrate',
    'calendarViewMode',
  };

  static const backupKeyPrefixes = <String>[
    'appProfileName_',
    'appProfileMobile_',
  ];

  final DateTime createdAt;

  /// Values are String, bool, int, double, or `List<String>`.
  final Map<String, Object> data;

  static bool isBackupKey(String key) =>
      backupKeys.contains(key) ||
      backupKeyPrefixes.any((prefix) => key.startsWith(prefix));

  static BackupSnapshot capture(
    SharedPreferences preferences, {
    DateTime? createdAt,
  }) {
    final data = <String, Object>{};
    for (final key in preferences.getKeys()) {
      if (!isBackupKey(key)) {
        continue;
      }
      final value = preferences.get(key);
      if (value is String || value is bool || value is int || value is double) {
        data[key] = value!;
      } else if (value is List<String>) {
        data[key] = List<String>.unmodifiable(value);
      }
    }
    return BackupSnapshot(
      createdAt: (createdAt ?? DateTime.now()).toUtc(),
      data: data,
    );
  }

  /// FNV-1a hash of the sorted payload. Used only to detect local changes.
  int get contentHash {
    final sortedKeys = data.keys.toList()..sort();
    final sorted = {for (final key in sortedKeys) key: data[key]};
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(jsonEncode(sorted))) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  String toJsonString() {
    return jsonEncode({
      'format': format,
      'version': version,
      'createdAt': createdAt.toIso8601String(),
      'data': data,
    });
  }

  static BackupSnapshot fromJsonString(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const BackupFormatException('The backup file is not valid JSON.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupFormatException(
        'The backup file has an invalid shape.',
      );
    }
    if (decoded['format'] != format) {
      throw const BackupFormatException(
        'This file is not a Total Reminders backup.',
      );
    }
    if (decoded['version'] != version) {
      throw const BackupFormatException(
        'This backup version is not supported.',
      );
    }
    final createdAt = DateTime.tryParse(decoded['createdAt'] as String? ?? '');
    final rawData = decoded['data'];
    if (createdAt == null || rawData is! Map<String, dynamic>) {
      throw const BackupFormatException('The backup file is missing data.');
    }

    final data = <String, Object>{};
    for (final entry in rawData.entries) {
      if (!isBackupKey(entry.key)) {
        continue;
      }
      final value = entry.value;
      if (value is String || value is bool || value is num) {
        data[entry.key] = value as Object;
      } else if (value is List && value.every((item) => item is String)) {
        data[entry.key] = List<String>.unmodifiable(value.cast<String>());
      } else {
        throw BackupFormatException('Unsupported value for ${entry.key}.');
      }
    }
    return BackupSnapshot(createdAt: createdAt.toUtc(), data: data);
  }

  /// Writes the snapshot into [preferences] and removes managed exact keys that
  /// are absent from the snapshot. Profile-name keys are never removed because
  /// they are per account and may belong to another signed-in user.
  Future<void> applyTo(SharedPreferences preferences) async {
    for (final key in preferences.getKeys()) {
      if (backupKeys.contains(key) && !data.containsKey(key)) {
        await preferences.remove(key);
      }
    }
    for (final entry in data.entries) {
      final value = entry.value;
      final saved = switch (value) {
        String() => await preferences.setString(entry.key, value),
        bool() => await preferences.setBool(entry.key, value),
        int() => await preferences.setInt(entry.key, value),
        double() => await preferences.setDouble(entry.key, value),
        List<String>() => await preferences.setStringList(entry.key, value),
        _ => false,
      };
      if (!saved) {
        throw StateError('Unable to restore ${entry.key}.');
      }
    }
  }
}
