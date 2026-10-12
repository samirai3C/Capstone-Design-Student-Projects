import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme.dart';
import '../../../core/errors/friendly_error.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/common.dart';
import '../../auth/providers/auth_providers.dart';
import '../providers/profile_providers.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: ref.read(currentProfileProvider).value?.fullName,
  );
  Uint8List? _newAvatar;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        imageQuality: 80,
      );
      if (file != null) {
        final bytes = await file.readAsBytes();
        setState(() => _newAvatar = bytes);
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final userId = ref.read(currentUserIdProvider).value!;
      await ref
          .read(profileRepositoryProvider)
          .updateProfile(
            userId: userId,
            fullName: _name.text,
            avatar: _newAvatar,
          );
      ref.invalidate(currentProfileProvider);
      ref.invalidate(publicProfileProvider(userId));
      if (!mounted) return;
      showSnack(context, 'Profile updated.');
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).value;
    final email = ref.read(profileRepositoryProvider).currentEmail;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: profile == null
          ? const LoadingView()
          : Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: _pickAvatar,
                      child: Stack(
                        children: [
                          _newAvatar != null
                              ? CircleAvatar(
                                  radius: 48,
                                  backgroundImage: MemoryImage(_newAvatar!),
                                )
                              : UserAvatar(
                                  name: profile.fullName,
                                  url: profile.avatarUrl,
                                  radius: 48,
                                ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.photo_camera_rounded,
                                size: 18,
                                color: AppColors.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _pickAvatar,
                    child: const Text('Change photo'),
                  ),
                  const SizedBox(height: 16),
                  Text('Name', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('profile-name'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    validator: Validators.fullName,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'University',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(profile.universityName ?? '–'),
                  const SizedBox(height: 20),
                  Text('Email', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Text(email ?? '–'),
                  const SizedBox(height: 32),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.navy,
                            ),
                          )
                        : const Text('Save'),
                  ),
                ],
              ),
            ),
    );
  }
}
