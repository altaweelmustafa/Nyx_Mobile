import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../theme/app_theme.dart';
import '../repositories/profile_repository.dart';
import '../widgets/form_page.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/options_sheet.dart';
import '../widgets/pressable.dart';
import '../widgets/thumbnail.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _repo = ProfileRepository();
  final _nameController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _avatarPath;
  bool _pickingAvatar = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final name = await _repo.getDisplayName();
    final avatarPath = await _repo.getAvatarPath();
    if (!mounted) return;
    setState(() {
      _nameController.text = name;
      _avatarPath = avatarPath;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    await _repo.setDisplayName(name);
    if (!mounted) return;
    NyxToast.show(context, 'Profile updated', icon: Icons.check_circle_outline);
    Navigator.of(context).pop();
  }

  void _pickAvatar() {
    showOptionsSheet(
      context,
      title: 'Profile Photo',
      options: [
        SheetOption(
          icon: Icons.photo_camera_outlined,
          label: 'Take Photo',
          onTap: () => _setAvatarFrom(ImageSource.camera),
        ),
        SheetOption(
          icon: Icons.photo_library_outlined,
          label: 'Choose from Gallery',
          onTap: () => _setAvatarFrom(ImageSource.gallery),
        ),
      ],
    );
  }

  Future<void> _setAvatarFrom(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 85);
    if (picked == null || !mounted) return;

    setState(() => _pickingAvatar = true);
    final dir = await getApplicationSupportDirectory();
    final savedPath = p.join(dir.path, 'avatar${p.extension(picked.path)}');
    await File(picked.path).copy(savedPath);
    await _repo.setAvatarPath(savedPath);

    if (!mounted) return;
    setState(() {
      _avatarPath = savedPath;
      _pickingAvatar = false;
    });
    NyxToast.show(context, 'Profile photo updated', icon: Icons.check_circle_outline);
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'Edit Profile',
      children: _loading
          ? const []
          : [
              const SizedBox(height: 8),
              Center(
                child: Pressable(
                  onTap: _pickingAvatar ? null : _pickAvatar,
                  semanticLabel: 'Change profile photo',
                  borderRadius: 56,
                  child: Stack(
                    children: [
                      CircleThumbnail(size: 112, imagePath: _avatarPath),
                      if (_pickingAvatar)
                        const Positioned.fill(
                          child: CircleAvatar(
                            backgroundColor: Colors.black45,
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.background,
                              width: 3,
                            ),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 16,
                            color: AppColors.background,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              // No autofocus: on a phone the keyboard would cover the photo
              // this screen is just as much about.
              LabelledField(
                label: 'Name',
                controller: _nameController,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
              ),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: BusyLabel('Save Profile', busy: _saving),
              ),
            ],
    );
  }
}
