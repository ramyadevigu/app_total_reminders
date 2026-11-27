import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Shows a recorder sheet. Returns the path of the finished temporary
/// recording, or null if the user cancelled.
Future<String?> showNoteAudioRecorderSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => const _NoteAudioRecorderSheet(),
  );
}

enum _RecorderStatus { idle, recording, paused }

class _NoteAudioRecorderSheet extends StatefulWidget {
  const _NoteAudioRecorderSheet();

  @override
  State<_NoteAudioRecorderSheet> createState() =>
      _NoteAudioRecorderSheetState();
}

class _NoteAudioRecorderSheetState extends State<_NoteAudioRecorderSheet> {
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _ticker;
  _RecorderStatus _status = _RecorderStatus.idle;
  Duration _elapsed = Duration.zero;
  String? _path;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ticker?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _status == _RecorderStatus.recording) {
        setState(() => _elapsed += const Duration(seconds: 1));
      }
    });
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _recorder.hasPermission()) {
        setState(() => _error = 'Microphone permission is required.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}${Platform.pathSeparator}recording_'
          '${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      _path = path;
      _elapsed = Duration.zero;
      _startTicker();
      setState(() => _status = _RecorderStatus.recording);
    } on Object catch (error) {
      setState(() => _error = 'Could not start recording: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _togglePause() async {
    if (_status == _RecorderStatus.recording) {
      await _recorder.pause();
      setState(() => _status = _RecorderStatus.paused);
    } else if (_status == _RecorderStatus.paused) {
      await _recorder.resume();
      setState(() => _status = _RecorderStatus.recording);
    }
  }

  Future<void> _stop() async {
    setState(() => _busy = true);
    _ticker?.cancel();
    final path = await _recorder.stop() ?? _path;
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop(path);
  }

  Future<void> _cancel() async {
    _ticker?.cancel();
    final path = await _recorder.stop() ?? _path;
    if (path != null) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  String _formatElapsed(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${duration.inHours > 0 ? '${duration.inHours}:' : ''}$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isPaused = _status == _RecorderStatus.paused;
    final hasStarted = _status != _RecorderStatus.idle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hasStarted
                ? (isPaused ? 'Paused' : 'Recording')
                : 'Voice recording',
            style: textTheme.titleMedium?.copyWith(
              fontFamily: 'Roboto',
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _formatElapsed(_elapsed),
            style: textTheme.displaySmall?.copyWith(
              fontFamily: 'Roboto',
              fontFeatures: const [FontFeature.tabularFigures()],
              color: colors.onSurface,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: colors.error)),
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: 'Cancel',
                icon: const Icon(Icons.close),
                onPressed: _busy ? null : _cancel,
              ),
              if (!hasStarted)
                IconButton.filled(
                  tooltip: 'Start recording',
                  iconSize: 36,
                  icon: const Icon(Icons.mic),
                  onPressed: _busy ? null : _start,
                )
              else ...[
                IconButton.filledTonal(
                  tooltip: isPaused ? 'Resume' : 'Pause',
                  iconSize: 28,
                  icon: Icon(isPaused ? Icons.play_arrow : Icons.pause),
                  onPressed: _busy ? null : _togglePause,
                ),
                IconButton.filled(
                  tooltip: 'Stop and save',
                  iconSize: 36,
                  icon: const Icon(Icons.stop),
                  onPressed: _busy ? null : _stop,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
