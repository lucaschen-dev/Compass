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
            'Compass saves the logo in black and white and makes a detected plain background transparent.',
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

class SchoolLogoImage extends StatelessWidget {
  const SchoolLogoImage({
    super.key,
    required this.bytes,
    required this.placeholder,
  });

  final Uint8List bytes;
  final Widget placeholder;

  static const _invert = ColorFilter.matrix(<double>[
    -1,
    0,
    0,
    0,
    255,
    0,
    -1,
    0,
    0,
    255,
    0,
    0,
    -1,
    0,
    255,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) => FutureBuilder<_LogoArtwork?>(
    key: ObjectKey(bytes),
    future: _logoArtwork[bytes] ??= _processLogo(
      bytes,
      requireSquare: false,
    ).then<_LogoArtwork?>((artwork) => artwork, onError: (Object _) => null),
    builder: (context, snapshot) {
      final artwork = snapshot.data;
      if (artwork == null) return placeholder;
      final image = Image.memory(
        artwork.bytes,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => placeholder,
      );
      final dark = Theme.of(context).brightness == Brightness.dark;
      return artwork.lightInk == null || artwork.lightInk == dark
          ? image
          : ColorFiltered(colorFilter: _invert, child: image);
    },
  );
}

typedef _LogoArtwork = ({Uint8List bytes, bool? lightInk});

final _logoArtwork = Expando<Future<_LogoArtwork?>>();

Future<Uint8List> prepareSchoolLogo(Uint8List source) async {
  final artwork = await _processLogo(source, requireSquare: true);
  _logoArtwork[artwork.bytes] = Future.value(artwork);
  return artwork.bytes;
}

Future<_LogoArtwork> _processLogo(
  Uint8List source, {
  required bool requireSquare,
}) async {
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
        if (requireSquare && width != height) {
          throw const SchoolRegistrationException(
            'The logo must be square. Choose an image with equal width and height.',
          );
        }
        final longestSide = width > height ? width : height;
        if (longestSide <= 720) {
          return ui.TargetImageSize(width: width, height: height);
        }
        return ui.TargetImageSize(
          width: (width * 720 / longestSide).round().clamp(1, 720),
          height: (height * 720 / longestSide).round().clamp(1, 720),
        );
      },
    );
    try {
      final frame = (await codec.getNextFrame()).image;
      try {
        final bytes = (await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final pixels = bytes.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        );
        final hasCutout = _clearLogoBackground(
          pixels,
          frame.width,
          frame.height,
        );
        final lightInk = _makeMonochrome(pixels);
        return (
          bytes: await _encodeLogo(pixels, frame.width, frame.height),
          lightInk: hasCutout ? lightInk : null,
        );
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

bool _clearLogoBackground(Uint8List pixels, int width, int height) {
  final pixelCount = width * height;
  final perimeter = {
    for (var x = 0; x < width; x++) ...[x, (height - 1) * width + x],
    for (var y = 0; y < height; y++) ...[y * width, (y + 1) * width - 1],
  };
  final hasTransparentEdge = perimeter.any((i) => pixels[i * 4 + 3] < 16);
  final samples = hasTransparentEdge
      ? Iterable<int>.generate(pixelCount)
      : perimeter;
  final clusters = <int, List<int>>{};
  for (final pixel in samples) {
    final offset = pixel * 4;
    if (pixels[offset + 3] != 255) continue;
    final r = pixels[offset], g = pixels[offset + 1], b = pixels[offset + 2];
    final shade = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
    final sample = clusters.putIfAbsent(shade, () => [0, 0, 0, 0]);
    sample[0] += 1;
    sample[1] += r;
    sample[2] += g;
    sample[3] += b;
  }
  if (clusters.isEmpty) return hasTransparentEdge;
  final sample = clusters.values.reduce((a, b) => a[0] >= b[0] ? a : b);
  final red = sample[1] ~/ sample[0];
  final green = sample[2] ~/ sample[0];
  final blue = sample[3] ~/ sample[0];

  bool matchesBackground(int offset) {
    // rawRgba is premultiplied. Compare with the candidate color at the same alpha.
    final alpha = pixels[offset + 3];
    final tolerance = (hasTransparentEdge ? 36 : 18) * alpha;
    return alpha > 0 &&
        (pixels[offset] * 255 - red * alpha).abs() <= tolerance &&
        (pixels[offset + 1] * 255 - green * alpha).abs() <= tolerance &&
        (pixels[offset + 2] * 255 - blue * alpha).abs() <= tolerance;
  }

  if (hasTransparentEdge) {
    // Some logos have transparent corners around a flat circular plate.
    // Keep existing cutouts unless a large plate surrounds contrasting artwork.
    final channels = [red, green, blue]..sort();
    final isPaleMatte = channels.first >= 235;
    final isColoredPlate = channels.last - channels.first >= 45;
    if (!isPaleMatte && !isColoredPlate) return true;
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
    if (backing >= pixelCount * .42 &&
        foreground >= backing * .035 &&
        foreground <= backing * .45) {
      _clearPlateRim(pixels, width, height);
      for (var offset = 0; offset < pixels.length; offset += 4) {
        if (matchesBackground(offset)) pixels.fillRange(offset, offset + 4, 0);
      }
    }
    return true;
  }

  // A busy image can have a dominant color. Only clear an unbroken matte
  // when the same color also covers most of the frame and its corners.
  final corners = {0, width - 1, pixelCount - width, pixelCount - 1};
  if (perimeter.where((i) => matchesBackground(i * 4)).length <
          perimeter.length * .75 ||
      corners.where((i) => matchesBackground(i * 4)).length <
          corners.length * .75) {
    return false;
  }

  final queue = Int32List(pixelCount);
  var length = 0;
  void clearIfBackground(int index) {
    final offset = index * 4;
    if (!matchesBackground(offset)) return;
    pixels.fillRange(offset, offset + 4, 0);
    queue[length++] = index;
  }

  for (final index in perimeter) {
    clearIfBackground(index);
  }
  for (var cursor = 0; cursor < length; cursor++) {
    final index = queue[cursor];
    final x = index % width;
    if (x > 0) clearIfBackground(index - 1);
    if (x < width - 1) clearIfBackground(index + 1);
    if (index >= width) clearIfBackground(index - width);
    if (index < pixelCount - width) clearIfBackground(index + width);
  }

  return length > 0;
}

void _clearPlateRim(Uint8List pixels, int width, int height) {
  // A light fringe can be baked into the edge of a previously cropped plate.
  // Take the edge from the original alpha before clearing the flat fill.
  final depth = ((width < height ? width : height) / 100).ceil();
  final rim = <int>[];
  bool isEdge(int index) => pixels[index * 4 + 3] < 240;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final index = y * width + x;
      if (pixels[index * 4 + 3] == 0) continue;
      if (x < depth ||
          x >= width - depth ||
          y < depth ||
          y >= height - depth ||
          isEdge(index - depth) ||
          isEdge(index + depth) ||
          isEdge(index - depth * width) ||
          isEdge(index + depth * width)) {
        rim.add(index);
      }
    }
  }
  for (final index in rim) {
    pixels.fillRange(index * 4, index * 4 + 4, 0);
  }
}

bool _makeMonochrome(Uint8List pixels) {
  var totalGray = 0;
  var totalAlpha = 0;
  for (var offset = 0; offset < pixels.length; offset += 4) {
    final gray =
        (54 * pixels[offset] +
            183 * pixels[offset + 1] +
            19 * pixels[offset + 2] +
            128) >>
        8;
    pixels[offset] = pixels[offset + 1] = pixels[offset + 2] = gray;
    totalGray += gray;
    totalAlpha += pixels[offset + 3];
  }
  if (totalAlpha == 0) {
    throw const SchoolRegistrationException(
      'Choose an image with a visible logo.',
    );
  }
  return totalGray * 2 > totalAlpha;
}

Future<Uint8List> _encodeLogo(Uint8List pixels, int width, int height) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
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
