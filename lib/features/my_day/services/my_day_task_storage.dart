import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/my_day_task.dart';

class MyDayTaskStorage {
  static const storageKey = 'my_day_tasks_v1';

  Future<List<MyDayTask>> loadTasks() async {
    final raw = (await SharedPreferences.getInstance()).getString(storageKey);
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return [
      for (final item in decoded)
        if (item is Map<String, dynamic>) MyDayTask.fromJson(item),
    ];
  }

  Future<void> saveTasks(List<MyDayTask> tasks) async {
    final saved = await (await SharedPreferences.getInstance()).setString(
      storageKey,
      jsonEncode([for (final task in tasks) task.toJson()]),
    );
    if (!saved) throw StateError('Unable to save My Day tasks.');
  }
}
