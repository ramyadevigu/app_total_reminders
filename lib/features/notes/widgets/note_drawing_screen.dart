import 'dart:convert';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

/// Stroke points are normalized to the canvas size (0..1). Widths are
/// relative to [NoteDrawingPainter.referenceWidth] so drawings scale with
/// the note's preview size.
class NoteDrawingStroke {
  const NoteDrawingStroke({
    required this.points,
    required this.color,
    required this.width,
    this.erase = false,
  });

  final List<Offset> points;
  final int color;
  final double width;
  final bool erase;

  Map<String, Object?> toJson() => {
    'p': [
      for (final point in points) [point.dx, point.dy],
    ],
    'c': color,
    'w': width,
    'e': erase,
  };

  factory NoteDrawingStroke.fromJson(Map<String, Object?> json) {
    final rawPoints = json['p'] as List? ?? const [];
    return NoteDrawingStroke(
      points: [
        for (final point in rawPoints)
          if (point is List && point.length == 2)
            Offset((point[0] as num).toDouble(), (point[1] as num).toDouble()),
      ],
      color: (json['c'] as num?)?.toInt() ?? 0xFF000000,
      width: (json['w'] as num?)?.toDouble() ?? 3,
      erase: json['e'] == true,
    );
  }
}

String encodeNoteDrawing(List<NoteDrawingStroke> strokes) {
  return jsonEncode({
    'strokes': [for (final stroke in strokes) stroke.toJson()],
  });
}

List<NoteDrawingStroke> decodeNoteDrawing(Object? data) {
  if (data is! String) {
    return [];
  }
  try {
    final decoded = jsonDecode(data);
    if (decoded is! Map || decoded['strokes'] is! List) {
      return [];
    }
    return [
      for (final stroke in decoded['strokes'] as List)
        if (stroke is Map)
          NoteDrawingStroke.fromJson(Map<String, Object?>.from(stroke)),
    ];
  } on FormatException {
    return [];
  }
}

class NoteDrawingPainter extends CustomPainter {
  const NoteDrawingPainter(this.strokes);

  static const referenceWidth = 400.0;

  final List<NoteDrawingStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    // Erasing uses BlendMode.clear, which needs an offscreen layer.
    canvas.saveLayer(Offset.zero & size, Paint());
    final scale = size.width / referenceWidth;
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) {
        continue;
      }
      final paint = Paint()
        ..color = Color(stroke.color)
        ..strokeWidth = stroke.width * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (stroke.erase) {
        paint.blendMode = BlendMode.clear;
      }
      final points = [
        for (final point in stroke.points)
          Offset(point.dx * size.width, point.dy * size.height),
      ];
      if (points.length == 1) {
        canvas.drawPoints(PointMode.points, points, paint);
      } else {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant NoteDrawingPainter oldDelegate) => true;
}

/// Opens the full-screen drawing canvas. Returns the encoded drawing when
/// the user saves, or null when they leave without saving.
Future<String?> openNoteDrawingScreen(
  BuildContext context, {
  String? initialData,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => NoteDrawingScreen(initialData: initialData),
    ),
  );
}

class NoteDrawingScreen extends StatefulWidget {
  const NoteDrawingScreen({super.key, this.initialData});

  final String? initialData;

  @override
  State<NoteDrawingScreen> createState() => _NoteDrawingScreenState();
}

class _NoteDrawingScreenState extends State<NoteDrawingScreen> {
  late final List<NoteDrawingStroke> _strokes;
  final List<NoteDrawingStroke> _redoStack = [];
  NoteDrawingStroke? _activeStroke;
  bool _erasing = false;
  int _colorIndex = 0;
  double _penWidth = 3;

  @override
  void initState() {
    super.initState();
    _strokes = decodeNoteDrawing(widget.initialData);
  }

  List<Color> _palette(ColorScheme colors) {
    return [colors.onSurface, colors.primary, colors.tertiary, colors.error];
  }

  Offset _normalize(Offset local, Size size) {
    return Offset(
      (local.dx / size.width).clamp(0.0, 1.0).toDouble(),
      (local.dy / size.height).clamp(0.0, 1.0).toDouble(),
    );
  }

  void _startStroke(Offset local, Size size) {
    final colors = Theme.of(context).colorScheme;
    setState(() {
      _redoStack.clear();
      _activeStroke = NoteDrawingStroke(
        points: [_normalize(local, size)],
        color: _palette(colors)[_colorIndex].toARGB32(),
        width: _penWidth,
        erase: _erasing,
      );
    });
  }

  void _extendStroke(Offset local, Size size) {
    final stroke = _activeStroke;
    if (stroke == null) {
      return;
    }
    setState(() => stroke.points.add(_normalize(local, size)));
  }

  void _endStroke() {
    final stroke = _activeStroke;
    if (stroke == null) {
      return;
    }
    setState(() {
      _strokes.add(stroke);
      _activeStroke = null;
    });
  }

  void _undo() {
    if (_strokes.isEmpty) {
      return;
    }
    setState(() => _redoStack.add(_strokes.removeLast()));
  }

  void _redo() {
    if (_redoStack.isEmpty) {
      return;
    }
    setState(() => _strokes.add(_redoStack.removeLast()));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final palette = _palette(colors);
    final visibleStrokes = [
      ..._strokes,
      ?_activeStroke,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Drawing'),
        actions: [
          IconButton(
            tooltip: 'Undo',
            onPressed: _strokes.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: _redoStack.isEmpty ? null : _redo,
            icon: const Icon(Icons.redo),
          ),
          IconButton(
            tooltip: 'Save drawing',
            onPressed: () =>
                Navigator.of(context).pop(encodeNoteDrawing(_strokes)),
            icon: const Icon(Icons.check),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final size = constraints.biggest;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (details) =>
                              _startStroke(details.localPosition, size),
                          onPanUpdate: (details) =>
                              _extendStroke(details.localPosition, size),
                          onPanEnd: (_) => _endStroke(),
                          onPanCancel: _endStroke,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: CustomPaint(
                              painter: NoteDrawingPainter(visibleStrokes),
                              size: Size.infinite,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.edit_outlined),
                        tooltip: 'Pen',
                      ),
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.cleaning_services_outlined),
                        tooltip: 'Eraser',
                      ),
                    ],
                    selected: {_erasing},
                    onSelectionChanged: (selection) =>
                        setState(() => _erasing = selection.first),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < palette.length; index++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Semantics(
                            button: true,
                            selected: index == _colorIndex,
                            label: 'Pen color ${index + 1}',
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _colorIndex = index;
                                _erasing = false;
                              }),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: palette[index],
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: index == _colorIndex
                                        ? colors.primary
                                        : colors.outlineVariant,
                                    width: index == _colorIndex ? 3 : 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(
                    width: 160,
                    child: Slider(
                      min: 1,
                      max: 12,
                      value: _penWidth,
                      label: _penWidth.round().toString(),
                      onChanged: (value) => setState(() => _penWidth = value),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
