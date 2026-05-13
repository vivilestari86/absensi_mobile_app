import 'dart:io';

import 'package:absensi_mobile/config/app_config.dart';
import 'package:flutter/material.dart';

class ProfilePhoto extends StatelessWidget {
  const ProfilePhoto({
    super.key,
    required this.photoPath,
    required this.radius,
    this.initial,
  });

  final String? photoPath;
  final double radius;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    final resolvedPhoto = AppConfig.resolveImageUrl(photoPath);
    final size = radius * 2;

    if (resolvedPhoto.isEmpty) {
      return _fallback();
    }

    final uri = Uri.tryParse(resolvedPhoto);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return ClipOval(
        child: Image.network(
          resolvedPhoto,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallbackImage(size),
        ),
      );
    }

    return ClipOval(
      child: Image.file(
        File(resolvedPhoto.replaceFirst('file://', '')),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallbackImage(size),
      ),
    );
  }

  Widget _fallback() {
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFEDE7F6),
      child: Text(
        _initialText(),
        style: TextStyle(
          color: const Color(0xFF6D28D9),
          fontSize: radius * 0.75,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _fallbackImage(double size) {
    return Container(
      width: size,
      height: size,
      color: const Color(0xFFEDE7F6),
      alignment: Alignment.center,
      child: Text(
        _initialText(),
        style: TextStyle(
          color: const Color(0xFF6D28D9),
          fontSize: radius * 0.75,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  String _initialText() {
    final value = initial?.trim();
    if (value == null || value.isEmpty) return '?';

    return value.substring(0, 1).toUpperCase();
  }
}
