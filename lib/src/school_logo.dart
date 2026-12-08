import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import 'campus_photo_media.dart';
import 'data/school_registry.dart';

const schoolLogoSourceMaxBytes = 20 * 1024 * 1024;
const schoolLogoSourceLimitLabel = '20 MB';

Future<Uint8List?> chooseSchoolLogo(
  BuildContext context, {
  Future<Uint8List?> Function() pick = pickSchoolLogoFile,
}) async {
  final choose = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('School logo requirements'),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose a square PNG, JPEG, or WebP with equal width and height.',
          ),
          SizedBox(height: 12),
          Text('The original file may be up to $schoolLogoSourceLimitLabel.'),
          SizedBox(height: 12),
          Text(
            'Compass clears the background and saves a transparent PNG. A plain background gives the clearest result.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Choose image'),
        ),
      ],
    ),
  );
  return choose == true && context.mounted ? pick() : null;
}

Future<Uint8List?> pickSchoolLogoFile() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'School logo',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        uniformTypeIdentifiers: ['public.image'],
      ),
    ],
  );
  if (file == null) return null;
  if (await file.length() > schoolLogoSourceMaxBytes) {
    throw const SchoolRegistrationException(
      'Choose a logo up to $schoolLogoSourceLimitLabel.',
    );
  }
  return prepareSchoolLogo(await file.readAsBytes());
}

final _schoolLogoArtwork = Expando<Future<Uint8List>>();

Future<Uint8List> schoolLogoArtwork(Uint8List source) =>
    _schoolLogoArtwork[source] ??= prepareSchoolLogo(source)
        .catchError((Object _) => source);

Future<Uint8List> prepareSchoolLogo(Uint8List source) async {
  if (source.length > schoolLogoSourceMaxBytes) {
    throw const SchoolRegistrationException(
      'Choose a logo up to $schoolLogoSourceLimitLabel.',
    );
  }
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(source);
    // Encoded ImageDescriptor dimensions are unavailable in browsers, so read
    // them while sizing the codec. This call also disposes the buffer.
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width != height) {
          throw const SchoolRegistrationException(
            'The logo must be square. Choose an image with equal width and height.',
          );
        }
        final edge = width.clamp(1, 720);
        return ui.TargetImageSize(width: edge, height: edge);
      },
    );
    try {
      final frame = (await codec.getNextFrame()).image;
      try {
        final edge = frame.width;
        final bytes = (await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final pixels = bytes.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        );
        _clearLogoBackground(pixels, edge);
        return await _encodeLogo(pixels, edge);
      } finally {
        frame.dispose();
      }
    } finally {
      codec.dispose();
    }
  } on SchoolRegistrationException {
    rethrow;
  } catch (_) {
    throw const SchoolRegistrationException(
      'Choose a valid square PNG, JPEG, or WebP image.',
    );
  }
}

void _clearLogoBackground(Uint8List pixels, int edge) {
  final perimeter = {
    for (var i = 0; i < edge; i++) ...[
      i,
      edge * (edge - 1) + i,
      i * edge,
      i * edge + edge - 1,
    ],
  };
  final hasTransparentEdge = perimeter.any((i) => pixels[i * 4 + 3] == 0);
  final samples = hasTransparentEdge
      ? Iterable<int>.generate(edge * edge)
            .where((i) => pixels[i * 4 + 3] >= 240)
      : perimeter;
  final clusters = <int, List<int>>{};
  for (final pixel in samples) {
    final offset = pixel * 4;
    final r = pixels[offset], g = pixels[offset + 1], b = pixels[offset + 2];
    final shade = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
    final sample = clusters.putIfAbsent(shade, () => [0, 0, 0, 0]);
    sample[0] += 1;
    sample[1] += r;
    sample[2] += g;
    sample[3] += b;
  }
  if (clusters.isEmpty) {
    throw const SchoolRegistrationException(
      'Choose an image with a visible logo.',
    );
  }
  final sample = clusters.values.reduce((a, b) => a[0] >= b[0] ? a : b);
  final red = sample[1] ~/ sample[0];
  final green = sample[2] ~/ sample[0];
  final blue = sample[3] ~/ sample[0];
  final queue = Int32List(edge * edge);
  var length = 0;

  bool matchesBackground(int offset) =>
      (pixels[offset] - red).abs() <= 30 &&
      (pixels[offset + 1] - green).abs() <= 30 &&
      (pixels[offset + 2] - blue).abs() <= 30;

  if (hasTransparentEdge) {
    // A pre-cut logo can still have a solid plate inside its transparent
    // margins. Require a dominant, contrasting plate before removing it.
    var backing = 0;
    var foreground = 0;
    for (var offset = 0; offset < pixels.length; offset += 4) {
      if (pixels[offset + 3] < 240) continue;
      if (matchesBackground(offset)) {
        backing++;
      } else {
        foreground++;
      }
    }
    if (backing < edge * edge * .42 ||
        foreground < backing * .035 ||
        foreground > backing * .45) {
      return;
    }
    // Remove the antialiased rim of the original plate before clearing
    // its interior. At this point the lettering still has its original edges.
    final rim = <int>[];
    final depth = (edge / 160).ceil();
    for (var y = 0; y < edge; y++) {
      for (var x = 0; x < edge; x++) {
        final i = y * edge + x;
        if (pixels[i * 4 + 3] == 0) continue;
        if (x < depth ||
            x >= edge - depth ||
            y < depth ||
            y >= edge - depth ||
            pixels[(i - depth) * 4 + 3] < 240 ||
            pixels[(i + depth) * 4 + 3] < 240 ||
            pixels[(i - depth * edge) * 4 + 3] < 240 ||
            pixels[(i + depth * edge) * 4 + 3] < 240) {
          rim.add(i);
        }
      }
    }
    for (final i in rim) {
      pixels.fillRange(i * 4, i * 4 + 4, 0);
    }
    for (var offset = 0; offset < pixels.length; offset += 4) {
      if (matchesBackground(offset)) pixels.fillRange(offset, offset + 4, 0);
    }
    return;
  }

  void clearIfBackground(int index) {
    final offset = index * 4;
    if (pixels[offset + 3] == 0 || !matchesBackground(offset)) return;
    pixels.fillRange(offset, offset + 4, 0);
    queue[length++] = index;
  }

  for (final index in perimeter) {
    clearIfBackground(index);
  }
  for (var cursor = 0; cursor < length; cursor++) {
    final index = queue[cursor];
    final x = index % edge;
    if (x > 0) clearIfBackground(index - 1);
    if (x < edge - 1) clearIfBackground(index + 1);
    if (index >= edge) clearIfBackground(index - edge);
    if (index < edge * (edge - 1)) clearIfBackground(index + edge);
  }

  if (length == edge * edge) {
    throw const SchoolRegistrationException(
      'The image is empty after removing its background. Choose an image with a visible logo.',
    );
  }
}

Future<Uint8List> _encodeLogo(Uint8List pixels, int edge) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: edge,
    height: edge,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  try {
    final codec = await descriptor.instantiateCodec();
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final png = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        return png.lengthInBytes <= schoolLogoMaxBytes
            ? png
            : await encodeBoundedPng(png, maxBytes: schoolLogoMaxBytes);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}
