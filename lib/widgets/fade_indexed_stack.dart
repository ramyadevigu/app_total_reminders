import 'package:flutter/widgets.dart';

import '../theme/app_design_tokens.dart';

/// Like [IndexedStack], but cross-fades between children.
///
/// Every child stays mounted so its state survives tab switches. Inactive
/// children are fully transparent, which skips painting them, and are removed
/// from hit testing and semantics.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack> {
  late int _previousIndex = widget.index;
  int _direction = 1;

  @override
  void didUpdateWidget(covariant FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _direction = widget.index >= oldWidget.index ? 1 : -1;
      _previousIndex = oldWidget.index;
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.resolve(context, AppMotion.component);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _FadeChild(
            active: i == widget.index,
            duration: duration,
            direction: i == widget.index
                ? _direction
                : i == _previousIndex
                ? -_direction
                : 0,
            child: widget.children[i],
          ),
      ],
    );
  }
}

class _FadeChild extends StatelessWidget {
  const _FadeChild({
    required this.active,
    required this.duration,
    required this.direction,
    required this.child,
  });

  final bool active;
  final Duration duration;
  final int direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: !active,
      child: IgnorePointer(
        ignoring: !active,
        child: AnimatedSlide(
          offset: active ? Offset.zero : Offset(direction * 0.025, 0),
          duration: duration,
          curve: AppMotion.enter,
          child: AnimatedOpacity(
            opacity: active ? 1 : 0,
            duration: duration,
            curve: AppMotion.enter,
            child: AnimatedScale(
              scale: active ? 1 : 0.992,
              duration: duration,
              curve: AppMotion.enter,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
