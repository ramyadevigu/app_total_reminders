import 'package:flutter/material.dart';

import '../../../theme/app_design_tokens.dart';
import '../../auth/services/google_auth_service.dart';
import '../services/drive_backup_service.dart';

class DriveBackupSection extends StatefulWidget {
  const DriveBackupSection({super.key});

  @override
  State<DriveBackupSection> createState() => _DriveBackupSectionState();
}

enum _BackupAction { connect, backUp, restore, toggleAuto }

class _DriveBackupSectionState extends State<DriveBackupSection> {
  final _service = DriveBackupService.instance;

  DriveBackupStatus? _status;
  _BackupAction? _busyAction;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    try {
      final status = await _service.loadStatus();
      if (mounted) {
        setState(() => _status = status);
      }
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Drive backup status',
        ),
      );
    }
  }

  bool get _isBusy => _busyAction != null;

  void _setMessage(String message, {bool isError = false}) {
    if (!mounted) {
      return;
    }
    setState(() {
      _message = message;
      _messageIsError = isError;
    });
  }

  Future<void> _run(
    _BackupAction action,
    Future<String> Function() task,
  ) async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _busyAction = action;
      _message = null;
    });
    try {
      final success = await task();
      _setMessage(success);
    } on DriveBackupConflictException {
      _setMessage(
        'Remote backup was changed from another device.',
        isError: true,
      );
    } on GoogleDriveAuthException catch (error) {
      _setMessage(error.message, isError: true);
    } on DriveBackupException catch (error) {
      _setMessage(error.message, isError: true);
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Drive backup',
        ),
      );
      _setMessage('Something went wrong. Please try again.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyAction = null);
      }
      await _refreshStatus();
    }
  }

  Future<void> _connect() {
    return _run(_BackupAction.connect, () async {
      final credential = await GoogleAuthService.instance.signInWithGoogle();
      if (credential == null) {
        return 'Google account connection was cancelled.';
      }
      final token = await GoogleAuthService.instance.driveAccessToken(
        interactive: true,
      );
      if (token == null) {
        return 'Google Drive connection was cancelled.';
      }
      return 'Connected to Google Drive.';
    });
  }

  Future<void> _backUpNow() {
    return _run(_BackupAction.backUp, () async {
      try {
        await _service.backUpNow();
      } on DriveBackupConflictException {
        if (!await _confirmOverwrite()) {
          return 'Backup cancelled. Remote backup was kept.';
        }
        await _service.backUpNow(overwriteRemote: true);
      }
      return 'Backup completed.';
    });
  }

  Future<void> _toggleAutoBackup(bool enable) {
    return _run(_BackupAction.toggleAuto, () async {
      if (!enable) {
        await _service.disableAutoBackup();
        return 'Automatic backup turned off.';
      }
      try {
        await _service.enableAutoBackup();
      } on DriveBackupConflictException {
        if (!await _confirmOverwrite()) {
          return 'Automatic backup was not turned on.';
        }
        await _service.enableAutoBackup(overwriteRemote: true);
      }
      return 'Automatic backup turned on.';
    });
  }

  Future<void> _restore() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore from Google Drive?'),
        content: const Text(
          'Your current reminders, notes, timers, and settings on this device '
          'will be replaced with the latest Google Drive backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await _run(_BackupAction.restore, () async {
      final backedUpAt = await _service.restore();
      return 'Restored backup from ${_formatDateTime(backedUpAt)}. '
          'Restart the app to refresh every screen.';
    });
  }

  Future<bool> _confirmOverwrite() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backup conflict'),
        content: const Text(
          'The Google Drive backup was changed from another device. Replace it '
          'with the data on this device?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep remote'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return result == true;
  }

  static String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final status = _status;
    final lastBackupAt = status?.lastBackupAt;
    final autoEnabled = status?.autoBackupEnabled ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.cloud_outlined),
          title: const Text('Google Drive'),
          subtitle: Text(
            lastBackupAt == null
                ? 'No backup yet'
                : 'Last backup ${_formatDateTime(lastBackupAt)}',
          ),
          trailing: _busyAction == _BackupAction.connect
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : TextButton(
                  key: const ValueKey('drive-connect-button'),
                  onPressed: _isBusy ? null : _connect,
                  child: const Text('Connect'),
                ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.backup_outlined),
          title: const Text('Back up now'),
          subtitle: const Text('Save app data to your Google Drive'),
          trailing: _busyAction == _BackupAction.backUp
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: _isBusy ? null : _backUpNow,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.autorenew_rounded),
          title: const Text('Automatic backup'),
          subtitle: const Text('Back up when the app goes to the background'),
          value: autoEnabled,
          onChanged: _isBusy || status == null ? null : _toggleAutoBackup,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.settings_backup_restore_rounded),
          title: const Text('Restore data'),
          subtitle: const Text('Replace this device\'s data with your backup'),
          trailing: _busyAction == _BackupAction.restore
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: _isBusy ? null : _restore,
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Row(
              children: [
                Icon(
                  _messageIsError
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 18,
                  color: _messageIsError
                      ? colorScheme.error
                      : colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    _message!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: _messageIsError
                          ? colorScheme.error
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
