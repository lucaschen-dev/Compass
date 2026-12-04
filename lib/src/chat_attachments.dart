import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'campus_photo_media.dart';

enum _PhotoSource { library, camera, files }

Future<String?> chooseChatPhoto(
  BuildContext context, {
  required int maxBytes,
}) async {
  final platform = defaultTargetPlatform;
  final mobile =
      !kIsWeb &&
      (platform == TargetPlatform.iOS || platform == TargetPlatform.android);
  final mac = !kIsWeb && platform == TargetPlatform.macOS;
  if (!mobile && !mac) return choosePhoto(maxBytes: maxBytes, width: 600);

  final source = await showModalBottomSheet<_PhotoSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Photo library'),
            onTap: () => Navigator.pop(context, _PhotoSource.library),
          ),
          if (mobile)
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(context, _PhotoSource.camera),
            ),
          ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: const Text('Browse files'),
            subtitle: const Text('Choose an image'),
            onTap: () => Navigator.pop(context, _PhotoSource.files),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  if (source == _PhotoSource.files) {
    return choosePhoto(maxBytes: maxBytes, width: 600);
  }

  Uint8List? bytes;
  if (mac) {
    bytes = await const MethodChannel('compass/macos_photo_library')
        .invokeMethod<Uint8List>('pickPhoto');
  } else {
    final photo = await ImagePicker().pickImage(
      source: source == _PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1440,
      maxHeight: 1440,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (photo != null) {
      if (await photo.length() > 8 * 1024 * 1024) {
        throw ArgumentError('Choose an image smaller than 8 MB.');
      }
      bytes = await photo.readAsBytes();
    }
  }
  if (bytes == null) return null;
  return base64Encode(await encodeBoundedPng(bytes, maxBytes: maxBytes));
}
