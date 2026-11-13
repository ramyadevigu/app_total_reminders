import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_design_tokens.dart';

typedef MyDayTaskSubmit = void Function({
  required String title,
  DateTime? dueDate,
  int? priority,
});

class MyDayTaskComposer extends StatefulWidget {
  const MyDayTaskComposer({
    super.key,
    required this.onSubmit,
    required this.onCancel,
    required this.today,
  });

  final MyDayTaskSubmit onSubmit;
  final VoidCallback onCancel;
  final DateTime today;

  @override
  State<MyDayTaskComposer> createState() => _MyDayTaskComposerState();
}

class _MyDayTaskComposerState extends State<MyDayTaskComposer> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  DateTime? _dueDate;
  int? _priority;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _controller.text.trim();
    if (title.isEmpty) {
      _focusNode.requestFocus();
      return;
    }
    widget.onSubmit(title: title, dueDate: _dueDate, priority: _priority);
    _controller.clear();
    setState(() {
      _dueDate = null;
      _priority = null;
    });
    _focusNode.requestFocus();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onCancel();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? widget.today,
      firstDate: DateTime(widget.today.year - 1),
      lastDate: DateTime(widget.today.year + 5),
    );
    if (picked != null && mounted) setState(() => _dueDate = picked);
  }

  static const _priorityLabels = {3: 'High', 2: 'Normal', 1: 'Low'};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dueLabel = _dueDate == null
        ? 'Due date'
        : MaterialLocalizations.of(context).formatShortDate(_dueDate!);

    return Card(
      elevation: AppElevation.subtle,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.compactCard),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.radio_button_unchecked, color: colorScheme.outline),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Focus(
                    onKeyEvent: _handleKey,
                    child: TextField(
                      key: const ValueKey('my-day-task-input'),
                      controller: _controller,
                      focusNode: _focusNode,
                      autofocus: true,
                      maxLines: 1,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        hintText: 'Enter a task',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('my-day-task-add'),
                  onPressed: _submit,
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.event_outlined, size: 18),
                  label: Text(dueLabel),
                  onPressed: _pickDueDate,
                ),
                PopupMenuButton<int?>(
                  tooltip: 'Priority',
                  onSelected: (value) => setState(() => _priority = value),
                  itemBuilder: (_) => [
                    const PopupMenuItem<int?>(value: null, child: Text('No priority')),
                    for (final entry in _priorityLabels.entries)
                      PopupMenuItem<int?>(value: entry.key, child: Text(entry.value)),
                  ],
                  child: Chip(
                    avatar: const Icon(Icons.flag_outlined, size: 18),
                    label: Text(_priority == null ? 'Priority' : _priorityLabels[_priority]!),
                  ),
                ),
                if (_dueDate != null || _priority != null)
                  IconButton(
                    tooltip: 'Clear options',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      _dueDate = null;
                      _priority = null;
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
