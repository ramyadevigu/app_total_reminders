import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/services/google_auth_service.dart';
import '../../reminders/services/reminder_storage.dart';
import '../models/backup_snapshot.dart';

class DriveBackupException implements Exception {
  const DriveBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when the Drive copy changed on another device after the last sync.
class DriveBackupConflictException implements Exception {
  const DriveBackupConflictException();

  @override
  String toString() =>
      'The backup on Google Drive was changed from another device.';
}

class DriveFileInfo {
  const DriveFileInfo({required this.id, required this.modifiedTime});

  final String id;
  final DateTime modifiedTime;
}

/// Minimal surface of the Drive app-data folder used for backups.
abstract class DriveAppDataApi {
  Future<DriveFileInfo?> findBackup(String accessToken);

  Future<DriveFileInfo> saveBackup(
    String accessToken, {
    String? fileId,
    required String content,
  });

  Future<String> downloadBackup(String accessToken, String fileId);
}

class HttpDriveAppDataApi implements DriveAppDataApi {
  HttpDriveAppDataApi({HttpClient? client})
    : _client = client ?? _createClient();

  static const backupFileName = 'total_reminders_backup.json';
  static const _requestTimeout = Duration(seconds: 30);

  final HttpClient _client;

  static HttpClient _createClient() {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);
    return client;
  }

  @override
  Future<DriveFileInfo?> findBackup(String accessToken) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'q': "name='$backupFileName'",
      'fields': 'files(id,modifiedTime)',
    });
    final json = await _sendJson('GET', uri, accessToken);
    final files = json['files'] as List<dynamic>? ?? const [];
    if (files.isEmpty) {
      return null;
    }
    return _fileInfo(files.first as Map<String, dynamic>);
  }

  @override
  Future<DriveFileInfo> saveBackup(
    String accessToken, {
    String? fileId,
    required String content,
  }) async {
    final boundary = 'total_reminders_${DateTime.now().microsecondsSinceEpoch}';
    final metadata = fileId == null
        ? {
            'name': backupFileName,
            'parents': ['appDataFolder'],
          }
        : {'name': backupFileName};
    final body = StringBuffer()
      ..write('--$boundary\r\n')
      ..write('Content-Type: application/json; charset=UTF-8\r\n\r\n')
      ..write(jsonEncode(metadata))
      ..write('\r\n--$boundary\r\n')
      ..write('Content-Type: application/json; charset=UTF-8\r\n\r\n')
      ..write(content)
      ..write('\r\n--$boundary--');
    final bytes = utf8.encode(body.toString());

    final path = fileId == null
        ? '/upload/drive/v3/files'
        : '/upload/drive/v3/files/$fileId';
    final uri = Uri.https('www.googleapis.com', path, {
      'uploadType': 'multipart',
      'fields': 'id,modifiedTime',
    });
    final json = await _sendJson(
      fileId == null ? 'POST' : 'PATCH',
      uri,
      accessToken,
      contentType: 'multipart/related; boundary=$boundary',
      body: bytes,
    );
    return _fileInfo(json);
  }

  @override
  Future<String> downloadBackup(String accessToken, String fileId) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$fileId', {
      'alt': 'media',
    });
    final request = await _client.getUrl(uri).timeout(_requestTimeout);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    final response = await request.close().timeout(_requestTimeout);
    final text = await _readText(response);
    _checkStatus(response.statusCode, text);
    return text;
  }

  Future<Map<String, dynamic>> _sendJson(
    String method,
    Uri uri,
    String accessToken, {
    String? contentType,
    List<int>? body,
  }) async {
    final text = await _send(
      method,
      uri,
      accessToken,
      contentType: contentType,
      body: body,
    );
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const DriveBackupException(
        'Google Drive returned an unexpected response.',
      );
    }
    return decoded;
  }

  Future<String> _send(
    String method,
    Uri uri,
    String accessToken, {
    String? contentType,
    List<int>? body,
  }) async {
    try {
      final request = await _client
          .openUrl(method, uri)
          .timeout(_requestTimeout);
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
      if (contentType != null && body != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, contentType);
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close().timeout(_requestTimeout);
      final text = await _readText(response);
      _checkStatus(response.statusCode, text);
      return text;
    } on TimeoutException {
      throw const DriveBackupException(
        'The connection timed out. Check your internet connection and try again.',
      );
    } on SocketException {
      throw const DriveBackupException(
        'No network connection. Check your internet connection and try again.',
      );
    } on HttpException {
      throw const DriveBackupException(
        'A network error occurred while contacting Google Drive.',
      );
    }
  }

  Future<String> _readText(HttpClientResponse response) {
    return response.transform(utf8.decoder).join().timeout(_requestTimeout);
  }

  void _checkStatus(int statusCode, String text) {
    if (statusCode >= 200 && statusCode < 300) {
      return;
    }
    if (statusCode == 401) {
      throw const DriveBackupException(
        'Google Drive access expired. Reconnect your Google account and try again.',
      );
    }
    if (statusCode == 403) {
      throw const DriveBackupException(
        'Google Drive permission was denied. Check the Drive access granted to Total Reminders.',
      );
    }
    if (statusCode == 404) {
      throw const DriveBackupException(
        'The backup file was not found on Google Drive.',
      );
    }
    throw DriveBackupException(
      'Google Drive request failed (HTTP $statusCode). $text',
    );
  }

  DriveFileInfo _fileInfo(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final modified = DateTime.tryParse(json['modifiedTime'] as String? ?? '');
    if (id == null || modified == null) {
      throw const DriveBackupException(
        'Google Drive returned incomplete file details.',
      );
    }
    return DriveFileInfo(id: id, modifiedTime: modified.toUtc());
  }
}

/// Coordinates manual and automatic backup to Google Drive app data.
class DriveBackupService {
  DriveBackupService({
    DriveAppDataApi? api,
    GoogleAuthService? auth,
    Future<SharedPreferences> Function()? getPreferences,
    DateTime Function()? now,
    Future<void> Function()? rescheduleReminders,
  }) : _api = api ?? HttpDriveAppDataApi(),
       _auth = auth ?? GoogleAuthService.instance,
       _getPreferences = getPreferences ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now,
       _rescheduleReminders =
           rescheduleReminders ??
           (() => ReminderStorage().rescheduleAllReminders());

  static final instance = DriveBackupService();

  static const _autoBackupKey = 'driveAutoBackupEnabled';
  static const _lastBackupAtKey = 'driveLastBackupAt';
  static const _lastBackupHashKey = 'driveLastBackupHash';
  static const _lastRemoteModifiedKey = 'driveLastRemoteModified';

  final DriveAppDataApi _api;
  final GoogleAuthService _auth;
  final Future<SharedPreferences> Function() _getPreferences;
  final DateTime Function() _now;
  final Future<void> Function() _rescheduleReminders;

  Future<DriveBackupStatus> loadStatus() async {
    final prefs = await _getPreferences();
    final lastBackupMillis = prefs.getInt(_lastBackupAtKey);
    return DriveBackupStatus(
      autoBackupEnabled: prefs.getBool(_autoBackupKey) ?? false,
      lastBackupAt: lastBackupMillis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastBackupMillis),
    );
  }

  /// Turning auto backup on first runs an interactive backup so that any
  /// conflict is reported to the user right away.
  Future<void> enableAutoBackup({bool overwriteRemote = false}) async {
    await backUpNow(overwriteRemote: overwriteRemote);
    final prefs = await _getPreferences();
    await prefs.setBool(_autoBackupKey, true);
  }

  Future<void> disableAutoBackup() async {
    final prefs = await _getPreferences();
    await prefs.setBool(_autoBackupKey, false);
  }

  /// Revokes the Drive grant for this device and turns off auto backup.
  Future<void> disconnect() async {
    await disableAutoBackup();
    final token = await _auth.driveAccessToken(interactive: false);
    if (token != null) {
      await _auth.clearDriveAccessToken(token);
    }
  }

  Future<DriveBackupResult> backUpNow({bool overwriteRemote = false}) async {
    final token = await _requireToken();
    final prefs = await _getPreferences();
    final snapshot = BackupSnapshot.capture(prefs, createdAt: _now());

    final remote = await _api.findBackup(token);
    if (!overwriteRemote && _hasConflict(prefs, remote)) {
      throw const DriveBackupConflictException();
    }

    final saved = await _api.saveBackup(
      token,
      fileId: remote?.id,
      content: snapshot.toJsonString(),
    );
    await prefs.setInt(
      _lastBackupAtKey,
      snapshot.createdAt.millisecondsSinceEpoch,
    );
    await prefs.setInt(_lastBackupHashKey, snapshot.contentHash);
    await prefs.setString(
      _lastRemoteModifiedKey,
      saved.modifiedTime.toIso8601String(),
    );
    return DriveBackupResult(backedUpAt: snapshot.createdAt);
  }

  /// Replaces local app data with the Drive backup. Returns when the app data
  /// has been written. Theme and notes may need a restart to fully refresh.
  Future<DateTime> restore() async {
    final token = await _requireToken();
    final remote = await _api.findBackup(token);
    if (remote == null) {
      throw const DriveBackupException('No backup was found on Google Drive.');
    }
    final content = await _api.downloadBackup(token, remote.id);
    final snapshot = BackupSnapshot.fromJsonString(content);

    final prefs = await _getPreferences();
    await snapshot.applyTo(prefs);
    await prefs.setInt(
      _lastBackupAtKey,
      snapshot.createdAt.millisecondsSinceEpoch,
    );
    await prefs.setInt(_lastBackupHashKey, snapshot.contentHash);
    await prefs.setString(
      _lastRemoteModifiedKey,
      remote.modifiedTime.toIso8601String(),
    );
    try {
      await _rescheduleReminders();
    } catch (_) {
      // Reminders are rescheduled on the next app start if this fails.
    }
    return snapshot.createdAt;
  }

  /// Uploads only when local data changed since the last sync. Never throws,
  /// so it is safe to call from lifecycle callbacks.
  Future<void> runAutomaticBackupIfNeeded() async {
    try {
      final prefs = await _getPreferences();
      if (prefs.getBool(_autoBackupKey) != true) {
        return;
      }
      final snapshot = BackupSnapshot.capture(prefs, createdAt: _now());
      if (prefs.getInt(_lastBackupHashKey) == snapshot.contentHash) {
        return;
      }
      final token = await _auth.driveAccessToken(interactive: false);
      if (token == null) {
        return;
      }
      final remote = await _api.findBackup(token);
      if (_hasConflict(prefs, remote)) {
        return;
      }
      final saved = await _api.saveBackup(
        token,
        fileId: remote?.id,
        content: snapshot.toJsonString(),
      );
      await prefs.setInt(
        _lastBackupAtKey,
        snapshot.createdAt.millisecondsSinceEpoch,
      );
      await prefs.setInt(_lastBackupHashKey, snapshot.contentHash);
      await prefs.setString(
        _lastRemoteModifiedKey,
        saved.modifiedTime.toIso8601String(),
      );
    } catch (_) {
      // Automatic backup is best effort. The next change or manual backup retries.
    }
  }

  Future<String> _requireToken() async {
    final token = await _auth.driveAccessToken(interactive: true);
    if (token == null) {
      throw const DriveBackupException(
        'Connect your Google account to use Google Drive backup.',
      );
    }
    return token;
  }

  bool _hasConflict(SharedPreferences prefs, DriveFileInfo? remote) {
    if (remote == null) {
      return false;
    }
    final recorded = DateTime.tryParse(
      prefs.getString(_lastRemoteModifiedKey) ?? '',
    );
    if (recorded == null) {
      return true;
    }
    return remote.modifiedTime.isAfter(recorded.toUtc());
  }
}

class DriveBackupStatus {
  const DriveBackupStatus({
    required this.autoBackupEnabled,
    required this.lastBackupAt,
  });

  final bool autoBackupEnabled;
  final DateTime? lastBackupAt;
}

class DriveBackupResult {
  const DriveBackupResult({required this.backedUpAt});

  final DateTime backedUpAt;
}
