import 'dart:async';

import 'package:flutter/material.dart';

const double dynamicReminderIconMinimumSize = 128;
const double dynamicReminderIconSourceWidth = 539;
const double dynamicReminderIconSourceHeight = 464;

@immutable
class DynamicReminderIconDateParts {
  const DynamicReminderIconDateParts({
    required this.day,
    required this.monthAbbreviation,
    required this.monthName,
  });

  final int day;
  final String monthAbbreviation;
  final String monthName;

  String get dayText => day.toString().padLeft(2, '0');

  factory DynamicReminderIconDateParts.from(DateTime date) {
    const abbreviations = <String>[
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    const names = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final monthIndex = date.month - 1;
    return DynamicReminderIconDateParts(
      day: date.day,
      monthAbbreviation: abbreviations[monthIndex],
      monthName: names[monthIndex],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DynamicReminderIconDateParts &&
          day == other.day &&
          monthAbbreviation == other.monthAbbreviation &&
          monthName == other.monthName;

  @override
  int get hashCode => Object.hash(day, monthAbbreviation, monthName);
}

Duration durationUntilLocalMidnight(DateTime now) {
  final nextMidnight = DateTime(now.year, now.month, now.day + 1);
  final duration = nextMidnight.difference(now);
  return duration.isNegative ? Duration.zero : duration;
}

Color dynamicReminderIconTextColor(Brightness brightness) =>
    brightness == Brightness.light
    ? const Color(0xFF202020)
    : const Color(0xFFF2F2F2);

class DynamicReminderIcon extends StatefulWidget {
  const DynamicReminderIcon({
    super.key,
    this.size = dynamicReminderIconMinimumSize,
    this.clock = DateTime.now,
  });

  final double size;
  final DateTime Function() clock;

  @override
  State<DynamicReminderIcon> createState() => _DynamicReminderIconState();
}

class _DynamicReminderIconState extends State<DynamicReminderIcon>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;
  late DynamicReminderIconDateParts _dateParts;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dateParts = DynamicReminderIconDateParts.from(widget.clock());
    _scheduleMidnightRefresh();
  }

  @override
  void didUpdateWidget(covariant DynamicReminderIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clock != widget.clock) {
      _refreshFromClock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshFromClock();
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) {
      setState(() {});
      _refreshFromClock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  void _refreshFromClock() {
    if (!mounted) {
      return;
    }
    final dateParts = DynamicReminderIconDateParts.from(widget.clock());
    if (dateParts != _dateParts) {
      setState(() => _dateParts = dateParts);
    }
    _scheduleMidnightRefresh();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final duration = durationUntilLocalMidnight(widget.clock());
    _midnightTimer = Timer(duration, () {
      if (!mounted) {
        return;
      }
      _refreshFromClock();
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveSize = widget.size < dynamicReminderIconMinimumSize
        ? dynamicReminderIconMinimumSize
        : widget.size;
    final assetPath = Theme.of(context).brightness == Brightness.light
        ? 'assets/images/Light Background.png'
        : 'assets/images/Dark Background.png';

    final icon = SizedBox(
      width: effectiveSize,
      height:
          effectiveSize *
          dynamicReminderIconSourceHeight /
          dynamicReminderIconSourceWidth,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: Image.asset(
              assetPath,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) =>
                  const SizedBox.expand(),
            ),
          ),
          ExcludeSemantics(
            child: CustomPaint(
              key: ValueKey(
                'dynamic-reminder-text-${_dateParts.day}-${_dateParts.monthAbbreviation}',
              ),
              painter: _DynamicReminderIconBitmapPainter(
                _dateParts,
                dynamicReminderIconTextColor(Theme.of(context).brightness),
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      container: true,
      label: 'Calendar, ${_dateParts.day} ${_dateParts.monthName}',
      excludeSemantics: true,
      child: icon,
    );
  }
}

class _DynamicReminderIconBitmapPainter extends CustomPainter {
  const _DynamicReminderIconBitmapPainter(this.dateParts, this.textColor);

  final DynamicReminderIconDateParts dateParts;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / dynamicReminderIconSourceWidth;
    final scaleY = size.height / dynamicReminderIconSourceHeight;
    canvas.scale(scaleX, scaleY);

    _drawText(
      canvas,
      text: dateParts.dayText,
      centerX: 160,
      baselineY: 260,
      height: 112,
    );
    _drawText(
      canvas,
      text: dateParts.monthAbbreviation,
      centerX: 160,
      baselineY: 360,
      height: 38,
    );
  }

  void _drawText(
    Canvas canvas, {
    required String text,
    required double centerX,
    required double baselineY,
    required double height,
  }) {
    final glyphHeight = height / 7;
    final glyphWidth = glyphHeight;
    final gap = glyphHeight * 0.18;
    var textWidth = 0.0;
    for (var index = 0; index < text.length; index++) {
      textWidth +=
          5 * glyphWidth + 4 * gap + (index == text.length - 1 ? 0 : gap * 2);
    }
    var cursorX = centerX - textWidth / 2;
    final top = baselineY - height;
    final paint = Paint()
      ..color = textColor
      ..style = PaintingStyle.fill;

    for (final character in text.split('')) {
      final pattern = _patterns[character];
      if (pattern == null) {
        cursorX += 5 * glyphWidth + gap * 6;
        continue;
      }
      for (var row = 0; row < 7; row++) {
        for (var column = 0; column < 5; column++) {
          if (pattern[row][column] != '1') {
            continue;
          }
          canvas.drawRect(
            Rect.fromLTWH(
              cursorX + column * (glyphWidth + gap),
              top + row * (glyphHeight + gap),
              glyphWidth - gap * 0.2,
              glyphHeight - gap * 0.2,
            ),
            paint,
          );
        }
      }
      cursorX += 5 * glyphWidth + gap * 6;
    }
  }

  @override
  bool shouldRepaint(covariant _DynamicReminderIconBitmapPainter oldDelegate) =>
      oldDelegate.dateParts != dateParts || oldDelegate.textColor != textColor;

  static const Map<String, List<String>> _patterns = <String, List<String>>{
    '0': <String>[
      '11111',
      '10001',
      '10001',
      '10001',
      '10001',
      '10001',
      '11111',
    ],
    '1': <String>[
      '00100',
      '01100',
      '00100',
      '00100',
      '00100',
      '00100',
      '01110',
    ],
    '2': <String>[
      '11111',
      '00001',
      '00001',
      '11111',
      '10000',
      '10000',
      '11111',
    ],
    '3': <String>[
      '11111',
      '00001',
      '00001',
      '01111',
      '00001',
      '00001',
      '11111',
    ],
    '4': <String>[
      '10001',
      '10001',
      '10001',
      '11111',
      '00001',
      '00001',
      '00001',
    ],
    '5': <String>[
      '11111',
      '10000',
      '10000',
      '11111',
      '00001',
      '00001',
      '11111',
    ],
    '6': <String>[
      '11111',
      '10000',
      '10000',
      '11111',
      '10001',
      '10001',
      '11111',
    ],
    '7': <String>[
      '11111',
      '00001',
      '00010',
      '00100',
      '01000',
      '01000',
      '01000',
    ],
    '8': <String>[
      '11111',
      '10001',
      '10001',
      '11111',
      '10001',
      '10001',
      '11111',
    ],
    '9': <String>[
      '11111',
      '10001',
      '10001',
      '11111',
      '00001',
      '00001',
      '11111',
    ],
    'A': <String>[
      '01110',
      '10001',
      '10001',
      '11111',
      '10001',
      '10001',
      '10001',
    ],
    'B': <String>[
      '11110',
      '10001',
      '10001',
      '11110',
      '10001',
      '10001',
      '11110',
    ],
    'C': <String>[
      '01111',
      '10000',
      '10000',
      '10000',
      '10000',
      '10000',
      '01111',
    ],
    'D': <String>[
      '11110',
      '10001',
      '10001',
      '10001',
      '10001',
      '10001',
      '11110',
    ],
    'E': <String>[
      '11111',
      '10000',
      '10000',
      '11110',
      '10000',
      '10000',
      '11111',
    ],
    'F': <String>[
      '11111',
      '10000',
      '10000',
      '11110',
      '10000',
      '10000',
      '10000',
    ],
    'G': <String>[
      '01111',
      '10000',
      '10000',
      '10111',
      '10001',
      '10001',
      '01111',
    ],
    'I': <String>[
      '01110',
      '00100',
      '00100',
      '00100',
      '00100',
      '00100',
      '01110',
    ],
    'J': <String>[
      '00111',
      '00010',
      '00010',
      '00010',
      '10010',
      '10010',
      '01100',
    ],
    'L': <String>[
      '10000',
      '10000',
      '10000',
      '10000',
      '10000',
      '10000',
      '11111',
    ],
    'M': <String>[
      '10001',
      '11011',
      '10101',
      '10101',
      '10001',
      '10001',
      '10001',
    ],
    'N': <String>[
      '10001',
      '11001',
      '10101',
      '10011',
      '10001',
      '10001',
      '10001',
    ],
    'O': <String>[
      '01110',
      '10001',
      '10001',
      '10001',
      '10001',
      '10001',
      '01110',
    ],
    'P': <String>[
      '11110',
      '10001',
      '10001',
      '11110',
      '10000',
      '10000',
      '10000',
    ],
    'R': <String>[
      '11110',
      '10001',
      '10001',
      '11110',
      '10100',
      '10010',
      '10001',
    ],
    'S': <String>[
      '01111',
      '10000',
      '10000',
      '01110',
      '00001',
      '00001',
      '11110',
    ],
    'T': <String>[
      '11111',
      '00100',
      '00100',
      '00100',
      '00100',
      '00100',
      '00100',
    ],
    'U': <String>[
      '10001',
      '10001',
      '10001',
      '10001',
      '10001',
      '10001',
      '01110',
    ],
    'V': <String>[
      '10001',
      '10001',
      '10001',
      '10001',
      '10001',
      '01010',
      '00100',
    ],
    'Y': <String>[
      '10001',
      '10001',
      '01010',
      '00100',
      '00100',
      '00100',
      '00100',
    ],
  };
}
