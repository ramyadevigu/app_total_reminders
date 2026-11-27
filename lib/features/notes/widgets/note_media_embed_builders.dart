import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'note_drawing_screen.dart';

/// Replaces the single-character embed at [node] with updated [data].
/// Keeps the current selection and does not steal focus from the editor.
void replaceNoteEmbedData(
  quill.QuillController controller,
  quill.Embed node,
  String embedType,
  String data,
) {
  controller.replaceText(
    node.documentOffset,
    1,
    quill.BlockEmbed(embedType, data),
    controller.selection,
    ignoreFocus: true,
  );
}

Map<String, Object?> _decodeEmbedData(String data) {
  try {
    final decoded = jsonDecode(data);
    if (decoded is Map) {
      return Map<String, Object?>.from(decoded);
    }
  } on FormatException {
    // Fall through to the empty map below.
  }
  return const {};
}

class NoteImageEmbedBuilder extends quill.EmbedBuilder {
  const NoteImageEmbedBuilder();

  static const embedType = 'smarana-image';
  static const defaultWidth = 240.0;
  static const _minWidth = 120.0;
  static const _maxWidth = 640.0;
  static const _widthStep = 40.0;

  static String encodeData({required String path, double? width}) {
    return jsonEncode({'path': path, 'width': width ?? defaultWidth});
  }

  @override
  String get key => embedType;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    return _NoteImageEmbed(
      key: ValueKey(embedContext.node.documentOffset),
      controller: embedContext.controller,
      node: embedContext.node,
      minWidth: _minWidth,
      maxWidth: _maxWidth,
      widthStep: _widthStep,
    );
  }
}

class _NoteImageEmbed extends StatefulWidget {
  const _NoteImageEmbed({
    super.key,
    required this.controller,
    required this.node,
    required this.minWidth,
    required this.maxWidth,
    required this.widthStep,
  });

  final quill.QuillController controller;
  final quill.Embed node;
  final double minWidth;
  final double maxWidth;
  final double widthStep;

  @override
  State<_NoteImageEmbed> createState() => _NoteImageEmbedState();
}

class _NoteImageEmbedState extends State<_NoteImageEmbed> {
  bool _selected = false;

  Map<String, Object?> get _data => _decodeEmbedData(widget.node.value.data);

  double get _width {
    final value = _data['width'];
    return value is num ? value.toDouble() : NoteImageEmbedBuilder.defaultWidth;
  }

  void _save({double? width, bool remove = false}) {
    if (remove) {
      widget.controller.replaceText(
        widget.node.documentOffset,
        1,
        '',
        widget.controller.selection,
        ignoreFocus: true,
      );
      return;
    }
    final path = _data['path'] as String? ?? '';
    replaceNoteEmbedData(
      widget.controller,
      widget.node,
      NoteImageEmbedBuilder.embedType,
      NoteImageEmbedBuilder.encodeData(path: path, width: width),
    );
  }

  void _resize(double delta) {
    final next = (_width + delta).clamp(
      widget.minWidth,
      widget.maxWidth,
    );
    _save(width: next.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final path = _data['path'] as String? ?? '';
    final file = File(path);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = _width.clamp(
          widget.minWidth,
          constraints.maxWidth,
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selected = !_selected),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    file,
                    width: width,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        width: width,
                        height: 120,
                        color: colors.surfaceContainerHighest,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: colors.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                ),
                if (_selected)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: 'Smaller',
                          icon: const Icon(Icons.photo_size_select_small),
                          onPressed: () => _resize(-widget.widthStep),
                        ),
                        IconButton(
                          tooltip: 'Larger',
                          icon: const Icon(Icons.photo_size_select_large),
                          onPressed: () => _resize(widget.widthStep),
                        ),
                        IconButton(
                          tooltip: 'Remove image',
                          icon: const Icon(Icons.delete_outline),
                          color: colors.error,
                          onPressed: () => _save(remove: true),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class NoteAudioEmbedBuilder extends quill.EmbedBuilder {
  const NoteAudioEmbedBuilder();

  static const embedType = 'smarana-audio';

  static String encodeData({required String path, required String name}) {
    return jsonEncode({'path': path, 'name': name});
  }

  @override
  String get key => embedType;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    return _NoteAudioEmbed(
      key: ValueKey(embedContext.node.documentOffset),
      controller: embedContext.controller,
      node: embedContext.node,
    );
  }
}

class _NoteAudioEmbed extends StatefulWidget {
  const _NoteAudioEmbed({
    super.key,
    required this.controller,
    required this.node,
  });

  final quill.QuillController controller;
  final quill.Embed node;

  @override
  State<_NoteAudioEmbed> createState() => _NoteAudioEmbedState();
}

class _NoteAudioEmbedState extends State<_NoteAudioEmbed> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSubscription;
  PlayerState _state = PlayerState.stopped;

  @override
  void initState() {
    super.initState();
    _stateSubscription = _player.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() => _state = state);
      }
    });
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  Map<String, Object?> get _data => _decodeEmbedData(widget.node.value.data);

  Future<void> _togglePlayback(String path) async {
    if (_state == PlayerState.playing) {
      await _player.pause();
    } else if (_state == PlayerState.paused) {
      await _player.resume();
    } else {
      await _player.play(DeviceFileSource(path));
    }
  }

  void _remove() {
    widget.controller.replaceText(
      widget.node.documentOffset,
      1,
      '',
      widget.controller.selection,
      ignoreFocus: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final path = _data['path'] as String? ?? '';
    final name = _data['name'] as String? ?? 'Recording';
    final isPlaying = _state == PlayerState.playing;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            IconButton.filledTonal(
              tooltip: isPlaying ? 'Pause' : 'Play',
              icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: () => _togglePlayback(path),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  fontFamily: 'Roboto',
                  color: colors.onSurface,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Remove recording',
              icon: const Icon(Icons.delete_outline),
              color: colors.error,
              onPressed: _remove,
            ),
          ],
        ),
      ),
    );
  }
}

class NoteDrawingEmbedBuilder extends quill.EmbedBuilder {
  const NoteDrawingEmbedBuilder();

  static const embedType = 'smarana-drawing';

  @override
  String get key => embedType;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    return _NoteDrawingEmbed(
      key: ValueKey(embedContext.node.documentOffset),
      controller: embedContext.controller,
      node: embedContext.node,
    );
  }
}

class _NoteDrawingEmbed extends StatelessWidget {
  const _NoteDrawingEmbed({
    super.key,
    required this.controller,
    required this.node,
  });

  final quill.QuillController controller;
  final quill.Embed node;

  Future<void> _edit(BuildContext context) async {
    final data = node.value.data;
    final updated = await openNoteDrawingScreen(context, initialData: data);
    if (updated == null || updated == data) {
      return;
    }
    replaceNoteEmbedData(
      controller,
      node,
      NoteDrawingEmbedBuilder.embedType,
      updated,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final strokes = decodeNoteDrawing(node.value.data);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GestureDetector(
        onTap: () => _edit(context),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: strokes.isEmpty
                ? Center(
                    child: Text(
                      'Tap to draw',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  )
                : CustomPaint(
                    painter: NoteDrawingPainter(strokes),
                    size: Size.infinite,
                  ),
          ),
        ),
      ),
    );
  }
}
