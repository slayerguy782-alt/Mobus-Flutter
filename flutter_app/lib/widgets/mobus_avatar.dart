import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

String _avatarInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  if (parts.length == 1) {
    final w = parts.first;
    return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

/// Reusable circular avatar supporting base64 data URLs, HTTPS URLs, and initials fallback.
class MobusAvatar extends StatelessWidget {
  const MobusAvatar({
    super.key,
    required this.photoUrl,
    required this.name,
    this.size = 40,
    this.backgroundColor = const Color(0xFF18181B),
    this.foregroundColor = Colors.white,
    this.borderColor,
    this.fallbackIcon,
  });

  final String? photoUrl;
  final String name;
  final double size;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final IconData? fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final raw = (photoUrl ?? '').trim();
    Widget child;

    if (raw.startsWith('data:image/')) {
      final commaIdx = raw.indexOf(',');
      if (commaIdx != -1 && commaIdx + 1 < raw.length) {
        try {
          final Uint8List bytes = base64Decode(raw.substring(commaIdx + 1));
          child = Image.memory(
            bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            width: size,
            height: size,
            errorBuilder: (_, __, ___) => _fallback(),
          );
        } catch (_) {
          child = _fallback();
        }
      } else {
        child = _fallback();
      }
    } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
      child = Image.network(
        raw,
        fit: BoxFit.cover,
        width: size,
        height: size,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    } else {
      child = _fallback();
    }

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: borderColor != null ? Border.all(color: borderColor!, width: 1.2) : null,
      ),
      child: child,
    );
  }

  Widget _fallback() {
    if (fallbackIcon != null) {
      return Center(
        child: Icon(
          fallbackIcon,
          color: foregroundColor,
          size: size * 0.52,
        ),
      );
    }
    return Center(
      child: Text(
        _avatarInitials(name),
        style: TextStyle(
          color: foregroundColor,
          fontSize: (size * 0.34).clamp(10.0, 22.0),
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

/// Picks an image from the device gallery and compresses it to fit Firestore's 40,000-char limit.
Future<String?> pickAndCompressAvatarDataUrl(ImagePicker picker) async {
  final picked = await picker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 160,
    maxHeight: 160,
    imageQuality: 62,
  );
  if (picked == null) return null;

  Uint8List bytes = await picked.readAsBytes();
  String dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';

  if (dataUrl.length > 39500) {
    final smaller = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 120,
      maxHeight: 120,
      imageQuality: 40,
    );
    if (smaller != null) {
      bytes = await smaller.readAsBytes();
      dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    }
  }

  if (dataUrl.length > 39500) {
    throw ArgumentError(
      'A fotografia selecionada é demasiado pesada. Escolha outra imagem.',
    );
  }

  return dataUrl;
}
