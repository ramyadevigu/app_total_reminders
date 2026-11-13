import 'package:flutter/material.dart';

import '../../../services/ui_sound_service.dart';
import '../../../theme/app_design_tokens.dart';
import '../models/my_day_task.dart';
import 'circular_task_checkbox.dart';

class MyDayTaskDetailSheet extends StatefulWidget {
  const MyDayTaskDetailSheet({
    super.key,
    required this.task,
    required this.today,
    required this.onChanged,
  });

  final MyDayTask task;
  final DateTime today;
  final ValueChanged<MyDayTask> onChanged;

  @override
  State<MyDayTaskDetailSheet> createState() => _MyDayTaskDetailSheetState();
}

class _MyDayTaskDetailSheetState extends State<MyDayTaskDetailSheet> {
  late MyDayTask _task = widget.task;
  late final TextEditingController _notesController = TextEditingController(
    text: widget.task.notes ?? '',
  );
  final _checklistController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    _checklistController.dispose();
    super.dispose();
  }

  void _update(MyDayTask task) {
    setState(() => _task = task);
    widget.onChanged(task);
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _task.dueDate ?? widget.today,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    _update(_task.copyWith(dueDate: DateTime(picked.year, picked.month, picked.day)));
  }

  void _addChecklistItem() {
    final title = _checklistController.text.trim();
    if (title.isEmpty) return;
    _checklistController.clear();
    _update(
      _task.copyWith(
        checklist: [
          ..._task.checklist,
          MyDayChecklistItem(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            title: title,
          ),
        ],
      ),
    );
  }

  void _toggleChecklistItem(MyDayChecklistItem item, bool completed) {
    UiSoundService.instance.play();
    _update(
      _task.copyWith(
        checklist: [
          for (final existing in _task.checklist)
            if (existing.id == item.id)
              existing.copyWith(completed: completed)
            else
              existing,
        ],
      ),
    );
  }

  void _removeChecklistItem(MyDayChecklistItem item) {
    _update(
      _task.copyWith(
        checklist: [
          for (final existing in _task.checklist)
            if (existing.id != item.id) existing,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final dueDate = _task.dueDate;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _task.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _DetailRow(
              label: 'Status',
              child: Wrap(
                spacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Not started'),
                    selected: !_task.isCompleted,
                    onSelected: (_) => _update(
                      _task.copyWith(clearCompletedAt: true),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Completed'),
                    selected: _task.isCompleted,
                    onSelected: (_) => _update(
                      _task.copyWith(completedAt: DateTime.now()),
                    ),
                  ),
                ],
              ),
            ),
            _DetailRow(
              label: 'Priority',
              child: Wrap(
                spacing: AppSpacing.xs,
                children: [
                  for (final option in const [
                    (null, 'None'),
                    (3, 'High'),
                    (2, 'Normal'),
                    (1, 'Low'),
                  ])
                    ChoiceChip(
                      label: Text(option.$2),
                      selected: _task.priority == option.$1,
                      onSelected: (_) => _update(
                        option.$1 == null
                            ? _task.copyWith(clearPriority: true)
                            : _task.copyWith(priority: option.$1),
                      ),
                    ),
                ],
              ),
            ),
            _DetailRow(
              label: 'Due date',
              child: Wrap(
                spacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.event_rounded, size: 18),
                    label: Text(
                      dueDate == null
                          ? 'Add due date'
                          : localizations.formatMediumDate(dueDate),
                    ),
                    onPressed: _pickDueDate,
                  ),
                  if (dueDate != null)
                    IconButton(
                      tooltip: 'Clear due date',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () =>
                          _update(_task.copyWith(clearDueDate: true)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Checklist',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final item in _task.checklist)
              Row(
                key: ValueKey('checklist-item-${item.id}'),
                children: [
                  CircularTaskCheckbox(
                    value: item.completed,
                    semanticLabel: item.title,
                    onChanged: (checked) => _toggleChecklistItem(item, checked),
                  ),
                  Expanded(
                    child: Text(
                      item.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: item.completed
                            ? colors.onSurfaceVariant
                            : colors.onSurface,
                        decoration: item.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove item',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _removeChecklistItem(item),
                  ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('my-day-checklist-input'),
                    controller: _checklistController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addChecklistItem(),
                    decoration: const InputDecoration(
                      hintText: 'Add a checklist item',
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Add item',
                  icon: Icon(Icons.add_rounded, color: colors.primary),
                  onPressed: _addChecklistItem,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Notes',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              key: const ValueKey('my-day-notes-input'),
              controller: _notesController,
              minLines: 3,
              maxLines: 8,
              decoration: InputDecoration(
                hintText: 'Add notes',
                filled: true,
                fillColor: colors.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.compactCard),
                  borderSide: BorderSide(color: colors.outlineVariant),
                ),
              ),
              onChanged: (value) {
                final trimmed = value.trim();
                _update(
                  trimmed.isEmpty
                      ? _task.copyWith(clearNotes: true)
                      : _task.copyWith(notes: value),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          child,
        ],
      ),
    );
  }
}
