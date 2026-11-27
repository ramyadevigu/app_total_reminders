import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../theme/app_design_tokens.dart';
import '../../backup/services/drive_backup_service.dart';
import '../../backup/widgets/drive_backup_section.dart';
import '../services/google_auth_service.dart';
import '../services/profile_avatar_store.dart';
import '../services/profile_mobile_store.dart';
import '../services/profile_name_store.dart';
import '../widgets/google_profile_avatar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.user, this.navigationDrawer});

  final User? user;
  final Widget? navigationDrawer;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isSigningOut = false;
  bool _isConnecting = false;
  bool _isUpdatingPicture = false;
  String? _loadingProfileNameFor;

  String _profileUserId(User? user) =>
      user?.uid ?? ProfileNameStore.localUserId;

  void _loadProfileName(User? user) {
    final userId = _profileUserId(user);
    if (_loadingProfileNameFor == userId) {
      return;
    }
    _loadingProfileNameFor = userId;
    ProfileNameStore.instance
        .load(userId: userId, googleName: user?.displayName ?? '')
        .catchError((Object error, StackTrace stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'Profile name loading',
            ),
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Unable to load the saved profile name.'),
              ),
            );
          }
        });
  }

  Future<void> _editName(User? user) async {
    final userId = _profileUserId(user);
    final googleName = user?.displayName ?? '';
    try {
      await ProfileNameStore.instance.load(
        userId: userId,
        googleName: googleName,
      );
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Profile name loading',
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to load the saved profile name.'),
          ),
        );
      }
      return;
    }
    if (!mounted) {
      return;
    }
    final currentName = ProfileNameStore.instance.nameFor(
      userId: userId,
      googleName: googleName,
    );
    final controller = TextEditingController(text: currentName);
    final formKey = GlobalKey<FormState>();
    var isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit Name'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value?.trim().isNotEmpty == true
                  ? null
                  : 'Name cannot be empty.',
              onFieldSubmitted: (_) {
                if (formKey.currentState?.validate() == true && !isSaving) {
                  setDialogState(() => isSaving = true);
                  _saveProfileName(
                    user,
                    controller.text,
                    dialogContext,
                    onFailure: () => setDialogState(() => isSaving = false),
                  );
                }
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () {
                      if (formKey.currentState?.validate() != true) {
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      _saveProfileName(
                        user,
                        controller.text,
                        dialogContext,
                        onFailure: () => setDialogState(() => isSaving = false),
                      );
                    },
              child: isSaving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    Future<void>.delayed(
      AppMotion.resolve(context, AppMotion.component),
      controller.dispose,
    );
  }

  Future<void> _saveProfileName(
    User? user,
    String name,
    BuildContext dialogContext, {
    required VoidCallback onFailure,
  }) async {
    try {
      await ProfileNameStore.instance.save(
        userId: _profileUserId(user),
        googleName: user?.displayName ?? '',
        name: name,
      );
      if (dialogContext.mounted) {
        Navigator.of(dialogContext).pop();
      }
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Profile name saving',
        ),
      );
      if (dialogContext.mounted) {
        ScaffoldMessenger.of(dialogContext).showSnackBar(
          const SnackBar(content: Text('Unable to save the profile name.')),
        );
        onFailure();
      }
    }
  }

  void _showError(
    String message, {
    required String library,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (error != null) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: library,
        ),
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _changeProfilePicture(User? user) async {
    if (_isUpdatingPicture) {
      return;
    }
    setState(() => _isUpdatingPicture = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final bytes = picked?.files.single.bytes;
      if (bytes == null) {
        return;
      }
      await ProfileAvatarStore.instance.save(_profileUserId(user), bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile picture updated.')),
        );
      }
    } on ArgumentError catch (error, stackTrace) {
      _showError(
        'Choose an image up to ${ProfileAvatarStore.maxImageBytes ~/ (1024 * 1024)} MB.',
        library: 'Profile picture saving',
        error: error,
        stackTrace: stackTrace,
      );
    } on Object catch (error, stackTrace) {
      _showError(
        'Unable to update the profile picture.',
        library: 'Profile picture saving',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingPicture = false);
      }
    }
  }

  Future<void> _removeProfilePicture(User? user) async {
    if (_isUpdatingPicture) {
      return;
    }
    setState(() => _isUpdatingPicture = true);
    try {
      await ProfileAvatarStore.instance.remove(_profileUserId(user));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile picture removed.')),
        );
      }
    } on Object catch (error, stackTrace) {
      _showError(
        'Unable to remove the profile picture.',
        library: 'Profile picture removal',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingPicture = false);
      }
    }
  }

  Future<void> _editMobileNumber(User? user) async {
    final userId = _profileUserId(user);
    await ProfileMobileStore.instance.load(userId);
    if (!mounted) {
      return;
    }
    final controller = TextEditingController(
      text: ProfileMobileStore.instance.mobileFor(userId) ?? '',
    );
    final formKey = GlobalKey<FormState>();
    var isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Mobile number'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Mobile number',
                hintText: 'Optional',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return null;
                }
                if (trimmed.replaceAll(RegExp(r'[^\d+]'), '').length < 7) {
                  return 'Enter a valid mobile number.';
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (formKey.currentState?.validate() != true) {
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      try {
                        await ProfileMobileStore.instance.save(
                          userId,
                          controller.text,
                        );
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      } on Object catch (error, stackTrace) {
                        FlutterError.reportError(
                          FlutterErrorDetails(
                            exception: error,
                            stack: stackTrace,
                            library: 'Mobile number saving',
                          ),
                        );
                        setDialogState(() => isSaving = false);
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Unable to save the mobile number.',
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    Future<void>.delayed(
      AppMotion.resolve(context, AppMotion.component),
      controller.dispose,
    );
  }

  Future<void> _connectGoogle() async {
    if (_isConnecting) {
      return;
    }
    setState(() => _isConnecting = true);
    try {
      await GoogleAuthService.instance.signInWithGoogle();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Google account connected.')),
        );
      }
    } on Object catch (error, stackTrace) {
      _showError(
        'Unable to connect the Google account.',
        library: 'Google account connection',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      if (mounted) {
        setState(() => _isConnecting = false);
      }
    }
  }

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }
    setState(() => _isSigningOut = true);

    try {
      await DriveBackupService.instance.disconnect();
      await GoogleAuthService.instance.signOut();
    } on Object catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Google sign-out',
        ),
      );
      if (!mounted) {
        return;
      }
      if (GoogleAuthService.instance.currentUser != null) {
        setState(() => _isSigningOut = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to sign out. Please try again.'),
          ),
        );
        return;
      }
    }

    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: widget.navigationDrawer,
      appBar: AppBar(
        leadingWidth: widget.navigationDrawer == null ? null : 104,
        title: const Text('Account Settings'),
        leading: widget.navigationDrawer == null
            ? null
            : SizedBox(
                width: 104,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Builder(
                      builder: (context) => IconButton(
                        key: const ValueKey('global-navigation-button'),
                        tooltip: 'Open navigation menu',
                        onPressed: () => Scaffold.of(context).openDrawer(),
                        icon: const Icon(Icons.menu_rounded),
                      ),
                    ),
                    if (Navigator.of(context).canPop())
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                  ],
                ),
              ),
      ),
      body: StreamBuilder<User?>(
        stream: GoogleAuthService.instance.authStateChanges,
        initialData: GoogleAuthService.instance.currentUser ?? widget.user,
        builder: (context, snapshot) {
          final user = snapshot.data ?? widget.user;
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Text('Profile information is unavailable.'),
              ),
            );
          }
          _loadProfileName(user);
          final profileUserId = _profileUserId(user);
          ProfileMobileStore.instance.load(profileUserId);

          final colorScheme = Theme.of(context).colorScheme;
          final textTheme = Theme.of(context).textTheme;
          final email = user?.email?.trim();
          return SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        elevation: AppElevation.subtle,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xl,
                            vertical: AppSpacing.xxl,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GoogleProfileAvatar(user: user, radius: 52),
                              const SizedBox(height: AppSpacing.lg),
                              AnimatedBuilder(
                                animation: ProfileNameStore.instance,
                                builder: (context, child) => Text(
                                  ProfileNameStore.instance.nameFor(
                                    userId: profileUserId,
                                    googleName: user?.displayName ?? '',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                email?.isNotEmpty == true
                                    ? email!
                                    : user == null
                                    ? 'Local profile'
                                    : 'Email unavailable',
                                textAlign: TextAlign.center,
                                style: textTheme.bodyLarge?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _SectionCard(
                        title: 'Personal information',
                        children: [
                          ListTile(
                            key: const ValueKey('edit-profile-name-button'),
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.badge_outlined),
                            title: const Text('Display name'),
                            subtitle: AnimatedBuilder(
                              animation: ProfileNameStore.instance,
                              builder: (context, _) => Text(
                                ProfileNameStore.instance.nameFor(
                                  userId: profileUserId,
                                  googleName: user?.displayName ?? '',
                                ),
                              ),
                            ),
                            trailing: const Icon(Icons.edit_outlined),
                            onTap: () => _editName(user),
                          ),
                          ListTile(
                            key: const ValueKey(
                              'change-profile-picture-button',
                            ),
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.photo_camera_outlined),
                            title: const Text('Profile picture'),
                            subtitle: const Text('Upload or change your photo'),
                            trailing: _isUpdatingPicture
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : null,
                            onTap: _isUpdatingPicture
                                ? null
                                : () => _changeProfilePicture(user),
                          ),
                          ListenableBuilder(
                            listenable: ProfileMobileStore.instance,
                            builder: (context, _) => ListTile(
                              key: const ValueKey('edit-mobile-number-button'),
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.phone_outlined),
                              title: const Text('Mobile number'),
                              subtitle: Text(
                                ProfileMobileStore.instance.mobileFor(
                                      profileUserId,
                                    ) ??
                                    'Not set',
                              ),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _editMobileNumber(user),
                            ),
                          ),
                          ListenableBuilder(
                            listenable: ProfileAvatarStore.instance,
                            builder: (context, _) =>
                                ProfileAvatarStore.instance.fileFor(
                                      profileUserId,
                                    ) ==
                                    null
                                ? const SizedBox.shrink()
                                : ListTile(
                                    key: const ValueKey(
                                      'remove-profile-picture-button',
                                    ),
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                    title: const Text('Remove profile picture'),
                                    subtitle: const Text(
                                      'Show your initials instead',
                                    ),
                                    onTap: _isUpdatingPicture
                                        ? null
                                        : () => _removeProfilePicture(user),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _SectionCard(
                        title: 'Google account',
                        children: [
                          ListTile(
                            key: const ValueKey('google-account-status'),
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              user == null
                                  ? Icons.cloud_off_outlined
                                  : Icons.cloud_done_outlined,
                            ),
                            title: Text(
                              user == null ? 'Not connected' : 'Connected',
                            ),
                            subtitle: Text(
                              user == null
                                  ? 'Optional backup. Local use works without Google.'
                                  : email?.isNotEmpty == true
                                  ? email!
                                  : 'Google account',
                            ),
                            trailing: _isConnecting
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : TextButton(
                                    key: const ValueKey(
                                      'google-account-connect-button',
                                    ),
                                    onPressed: _isConnecting
                                        ? null
                                        : user == null
                                        ? _connectGoogle
                                        : _signOut,
                                    child: Text(
                                      user == null ? 'Connect' : 'Disconnect',
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _SectionCard(
                        title: 'Backup & restore',
                        children: const [DriveBackupSection()],
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (user != null)
                        _SectionCard(
                          title: 'Account',
                          children: [
                            ListTile(
                              key: const ValueKey('sign-out-button'),
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.logout),
                              title: const Text('Logout'),
                              subtitle: const Text(
                                'Disconnect Google and continue using local data',
                              ),
                              trailing: _isSigningOut
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.chevron_right),
                              onTap: _isSigningOut ? null : _signOut,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: AppElevation.subtle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.xs),
            ...children,
          ],
        ),
      ),
    );
  }
}
