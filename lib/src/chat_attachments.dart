import 'dart:convert';
import 'dart:math' as math;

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

  const rowHeight = 44.0;
  const menuWidth = 206.0;
  const menuPadding = EdgeInsets.symmetric(vertical: 5);
  final overlay =
      Navigator.of(
            context,
            rootNavigator: true,
          ).overlay!.context.findRenderObject()
          as RenderBox;
  Offset position() {
    final button = context.findRenderObject() as RenderBox;
    return button.localToGlobal(Offset.zero, ancestor: overlay);
  }

  var lastPosition = position();
  final choices = [
    (_PhotoSource.library, Icons.photo_library_outlined, 'Photo library'),
    if (mobile) (_PhotoSource.camera, Icons.photo_camera_outlined, 'Camera'),
    (_PhotoSource.files, Icons.folder_open_outlined, 'Browse files'),
  ];
  final height = rowHeight * choices.length + menuPadding.vertical;
  final source = await showGeneralDialog<_PhotoSource>(
    context: context,
    requestFocus: false,
    barrierColor: Colors.transparent,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 155),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .012), end: Offset.zero).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
    pageBuilder: (menuContext, _, _) => LayoutBuilder(
      builder: (menuContext, max) {
        if (context.mounted && overlay.attached) lastPosition = position();
        final safe = MediaQuery.paddingOf(menuContext);
        final width = (max.maxWidth - safe.horizontal - 20).clamp(
          0.0,
          menuWidth,
        );
        final minLeft = safe.left + 10;
        final left = lastPosition.dx.clamp(
          minLeft,
          math.max(minLeft, max.maxWidth - safe.right - width - 10),
        );
        final bottom =
            math.min(max.maxHeight - safe.bottom, lastPosition.dy) - 8;
        final available = math.max(0.0, bottom - safe.top - 8);
        final menuHeight = math.min(height, available);
        return Stack(
          children: [
            Positioned(
              left: left.toDouble(),
              top: bottom - menuHeight,
              width: width,
              height: menuHeight,
              child: CompassGlass(
                radius: BorderRadius.circular(15),
                floating: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(
                    padding: menuPadding,
                    child: Column(
                      key: const ValueKey('chat-attachment-menu'),
                      children: [
                        for (final (kind, icon, label) in choices)
                          SizedBox(
                            height: rowHeight,
                            child: ListTile(
                              minTileHeight: rowHeight,
                              dense: true,
                              leading: Icon(icon, size: compassActionIconSize),
                              title: Text(label),
                              onTap: () => Navigator.pop(menuContext, kind),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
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
