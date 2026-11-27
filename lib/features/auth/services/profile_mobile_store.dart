import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProfileMobileStore extends ChangeNotifier {
  ProfileMobileStore({Future<SharedPreferences> Function()? getPreferences})
    : _getPreferences = getPreferences ?? SharedPreferences.getInstance;

  static final instance = ProfileMobileStore();
  static const _keyPrefix = 'appProfileMobile_';

  final Future<SharedPreferences> Function() _getPreferences;
  final Map<String, String?> _mobileNumbers = {};
  final Set<String> _loadedUserIds = {};

  String? mobileFor(String userId) {
    final value = _mobileNumbers[userId]?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> load(String userId) async {
    if (_loadedUserIds.contains(userId)) {
      return;
    }
    final preferences = await _getPreferences();
    final saved = preferences.getString('$_keyPrefix$userId')?.trim();
    _mobileNumbers[userId] = saved?.isNotEmpty == true ? saved : null;
    _loadedUserIds.add(userId);
    notifyListeners();
  }

  Future<void> save(String userId, String mobileNumber) async {
    final trimmed = mobileNumber.trim();
    final preferences = await _getPreferences();
    final saved = trimmed.isEmpty
        ? await preferences.remove('$_keyPrefix$userId')
        : await preferences.setString('$_keyPrefix$userId', trimmed);
    if (!saved) {
      throw StateError('Unable to save the mobile number.');
    }
    _mobileNumbers[userId] = trimmed.isEmpty ? null : trimmed;
    _loadedUserIds.add(userId);
    notifyListeners();
  }
}
