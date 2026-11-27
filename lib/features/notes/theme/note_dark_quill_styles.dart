import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

// flutter_quill's default dark checkbox is nearly invisible on dark surfaces,
// so dark mode uses light fills and outlines.
quill.DefaultStyles darkNoteQuillStyles(BuildContext context) {
  final base = quill.DefaultStyles.getInstance(context);
  return base.merge(
    quill.DefaultStyles(
      lists: base.lists?.copyWith(
        checkboxUIBuilder: _DarkNoteCheckboxBuilder(),
      ),
    ),
  );
}

class _DarkNoteCheckboxBuilder extends quill.QuillCheckboxBuilder {
  _DarkNoteCheckboxBuilder();

  @override
  Widget build({
    required BuildContext context,
    required bool isChecked,
    required ValueChanged<bool> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    const lightFill = Color(0xFFE8EAED);
    const lightOutline = Color(0xFFD0D3D8);
    return Container(
      alignment: AlignmentDirectional.centerEnd,
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: SizedBox(
        width: 18,
        height: 18,
        child: Material(
          color: isChecked ? lightFill : colorScheme.surface,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: lightOutline, width: 1.5),
            borderRadius: BorderRadius.circular(3),
          ),
          child: InkWell(
            onTap: () => onChanged(!isChecked),
            child: isChecked
                ? Icon(Icons.check, size: 18, color: colorScheme.surface)
                : null,
          ),
        ),
      ),
    );
  }
}
