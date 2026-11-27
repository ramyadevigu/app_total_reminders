import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProfileAvatarStore extends ChangeNotifier {
  ProfileAvatarStore({
    Future<SharedPreferences> Function()? getPreferences,
    Future<Directory> Function()? getAvatarDirectory,
  }) : _getPreferences = getPreferences ?? SharedPreferences.getInstance,
       _getAvatarDirectory = getAvatarDirectory ?? _defaultAvatarDirectory;

  static final instance = ProfileAvatarStore();

  static const maxImageBytes = 5 * 1024 * 1024;
  static const _keyPrefix = 'appProfileAvatar_';

  final Future<SharedPreferences> Function() _getPreferences;
  final Future<Directory> Function() _getAvatarDirectory;
  final Map<String, File> _files = {};

  static Future<Directory> _defaultAvatarDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory(
      '${documents.path}${Platform.pathSeparator}profile_avatars',
    );
  }

  File? fileFor(String userId) => _files[userId];

  Future<void> load(String userId) async {
    final preferences = await _getPreferences();
    final fileName = preferences.getString('$_keyPrefix$userId');
    File? file;
    if (fileName != null && fileName.isNotEmpty) {
      final directory = await _getAvatarDirectory();
      final candidate = File(
        '${directory.path}${Platform.pathSeparator}$fileName',
      );
      if (await candidate.exists()) {
        file = candidate;
      }
    }
    if (_files[userId]?.path == file?.path) {
      return;
    }
    if (file == null) {
      _files.remove(userId);
    } else {
      _files[userId] = file;
    }
    notifyListeners();
  }

  Future<void> save(String userId, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxImageBytes) {
      throw ArgumentError.value(
        bytes.length,
        'bytes',
        'Profile pictures must be between 1 byte and 5 MB.',
      );
    }
    final preferences = await _getPreferences();
    final directory = await _getAvatarDirectory();
    await directory.create(recursive: true);

    final fileName = '${userId}_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);

    final saved = await preferences.setString('$_keyPrefix$userId', fileName);
    if (!saved) {
      await _deleteQuietly(file);
      throw StateError('Unable to save the profile picture.');
    }

    final previous = _files[userId];
    _files[userId] = file;
    notifyListeners();
    if (previous != null) {
      await _deleteQuietly(previous);
    }
  }

  Future<void> remove(String userId) async {
    final preferences = await _getPreferences();
    final removed = await preferences.remove('$_keyPrefix$userId');
    if (!removed) {
      throw StateError('Unable to remove the profile picture.');
    }

    final previous = _files.remove(userId);
    notifyListeners();
    if (previous != null) {
      await _deleteQuietly(previous);
    }
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // The orphaned image is harmless; the preference already points elsewhere.
    }
  }
}
