import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/profile_avatar_store.dart';
import '../services/profile_name_store.dart';

/// Shows the user's local profile picture, then their Google photo, then
/// initials, and finally a generic icon.
class GoogleProfileAvatar extends StatefulWidget {
  const GoogleProfileAvatar({
    super.key,
    this.user,
    required this.radius,
  });

  final User? user;
  final double radius;

  @override
  State<GoogleProfileAvatar> createState() => _GoogleProfileAvatarState();
}

class _GoogleProfileAvatarState extends State<GoogleProfileAvatar> {
  final _avatarStore = ProfileAvatarStore.instance;
  final _nameStore = ProfileNameStore.instance;

  @override
  void initState() {
    super.initState();
    _loadStores();
  }

  @override
  void didUpdateWidget(GoogleProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?.uid != widget.user?.uid) {
      _loadStores();
    }
  }

  void _loadStores() {
    final user = widget.user;
    final userId = user?.uid ?? ProfileNameStore.localUserId;
    _avatarStore.load(userId);
    _nameStore.load(
      userId: userId,
      googleName: user?.displayName ?? '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = widget.radius;
    final user = widget.user;
    final userId = user?.uid ?? ProfileNameStore.localUserId;
    final photoUrl = user?.photoURL;

    return ListenableBuilder(
      listenable: Listenable.merge([_avatarStore, _nameStore]),
      builder: (context, _) {
        final localFile = _avatarStore.fileFor(userId);
        final initials = _initials(
          _nameStore.nameFor(
            userId: userId,
            googleName: user?.displayName ?? '',
          ),
        );
        final fallback = _fallback(colorScheme, initials, radius);

        final Widget? image;
        if (localFile != null) {
          image = _localImage(localFile, radius, fallback);
        } else if (photoUrl != null && photoUrl.isNotEmpty) {
          image = Image.network(
            photoUrl,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => fallback,
          );
        } else {
          image = null;
        }

        return CircleAvatar(
          radius: radius,
          backgroundColor: colorScheme.secondaryContainer,
          child: image == null ? fallback : ClipOval(child: image),
        );
      },
    );
  }

  Widget _localImage(File file, double radius, Widget fallback) {
    return Image.file(
      file,
      key: ValueKey(file.path),
      width: radius * 2,
      height: radius * 2,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }

  Widget _fallback(ColorScheme colorScheme, String initials, double radius) {
    if (initials.isEmpty) {
      return Icon(
        Icons.person_outline,
        color: colorScheme.onSecondaryContainer,
        size: radius,
      );
    }
    return Text(
      initials,
      style: TextStyle(
        color: colorScheme.onSecondaryContainer,
        fontSize: radius * 0.8,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) {
      return '';
    }
    return words.take(2).map((word) => word[0]).join().toUpperCase();
  }
}
