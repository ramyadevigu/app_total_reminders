import 'package:flutter/material.dart';

import '../../../theme/app_design_tokens.dart';

class CircularTaskCheckbox extends StatelessWidget {
  const CircularTaskCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? semanticLabel;

  static const double _size = 24;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final duration = AppMotion.resolve(context, AppMotion.micro);

    return Semantics(
      checked: value,
      label: semanticLabel,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxs),
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.standard,
            width: _size,
            height: _size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: value ? colorScheme.primary : Colors.transparent,
              border: Border.all(
                color: value ? colorScheme.primary : colorScheme.outline,
                width: 2,
              ),
            ),
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: AppMotion.standard,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: value
                  ? Icon(
                      Icons.check_rounded,
                      key: const ValueKey('checked'),
                      size: 16,
                      color: colorScheme.onPrimary,
                    )
                  : const SizedBox.shrink(key: ValueKey('unchecked')),
            ),
          ),
        ),
      ),
    );
  }
}
