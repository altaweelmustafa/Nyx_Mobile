import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class CircleThumbnail extends StatelessWidget {
  final double size;
  final String? imagePath; // local file path (saved avatar), or a URL on web

  const CircleThumbnail({super.key, required this.size, this.imagePath});

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: imagePath != null && imagePath!.startsWith('http')
            ? Image.network(
                imagePath!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _placeholder(),
              )
            : imagePath != null
            ? Image.file(
                File(imagePath!),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _placeholder(),
              )
            : _placeholder(),
      ),
    );
  }

  Widget _placeholder() => ColoredBox(
    color: AppColors.surfaceHighest,
    child: Icon(
      Icons.person_rounded,
      size: size * 0.6,
      color: AppColors.textSecondary,
    ),
  );
}
