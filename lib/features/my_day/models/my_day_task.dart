class MyDayChecklistItem {
  const MyDayChecklistItem({
    required this.id,
    required this.title,
    this.completed = false,
  });

  factory MyDayChecklistItem.fromJson(Map<String, dynamic> json) =>
      MyDayChecklistItem(
        id: json['id'] as String,
        title: json['title'] as String,
        completed: json['completed'] == true,
      );

  final String id;
  final String title;
  final bool completed;

  MyDayChecklistItem copyWith({String? title, bool? completed}) =>
      MyDayChecklistItem(
        id: id,
        title: title ?? this.title,
        completed: completed ?? this.completed,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'completed': completed,
  };
}

class MyDayTask {
  const MyDayTask({
    required this.id,
    required this.title,
    required this.createdAt,
    this.dueDate,
    this.priority,
    this.completedAt,
    this.notes,
    this.checklist = const [],
  });

  factory MyDayTask.fromJson(Map<String, dynamic> json) => MyDayTask(
    id: json['id'] as String,
    title: json['title'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    dueDate: _parseDate(json['dueDate']),
    priority: _parsePriority(json['priority']),
    completedAt: _parseDate(json['completedAt']),
    notes: json['notes'] as String?,
    checklist: [
      for (final item in (json['checklist'] as List<dynamic>? ?? const []))
        if (item is Map<String, dynamic>) MyDayChecklistItem.fromJson(item),
    ],
  );

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime? dueDate;

  /// 3 = high, 2 = normal, 1 = low. Null means no priority.
  final int? priority;
  final DateTime? completedAt;
  final String? notes;
  final List<MyDayChecklistItem> checklist;

  bool get isCompleted => completedAt != null;

  MyDayTask copyWith({
    String? title,
    DateTime? dueDate,
    bool clearDueDate = false,
    int? priority,
    bool clearPriority = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    String? notes,
    bool clearNotes = false,
    List<MyDayChecklistItem>? checklist,
  }) {
    return MyDayTask(
      id: id,
      title: title ?? this.title,
      createdAt: createdAt,
      dueDate: clearDueDate ? null : dueDate ?? this.dueDate,
      priority: clearPriority ? null : priority ?? this.priority,
      completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,
      notes: clearNotes ? null : notes ?? this.notes,
      checklist: checklist ?? this.checklist,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'dueDate': dueDate?.toIso8601String(),
    'priority': priority,
    'completedAt': completedAt?.toIso8601String(),
    'notes': notes,
    'checklist': [for (final item in checklist) item.toJson()],
  };

  static DateTime? _parseDate(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  static int? _parsePriority(Object? value) =>
      value is int && value >= 1 && value <= 3 ? value : null;
}
