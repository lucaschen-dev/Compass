import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:compass_flutter/src/school_logo.dart';
import 'package:compass_flutter/src/data/school_registry.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _logo(
  int width,
  int height, {
  required bool transparent,
}) async {
  return _draw(width, height, (canvas) {
    if (!transparent) {
      canvas.drawColor(const ui.Color(0xfffcfcfc), ui.BlendMode.src);
    }
    canvas.drawRect(
      const ui.Rect.fromLTWH(16, 16, 24, 24),
      ui.Paint()..color = const ui.Color(0xff345fa8),
    );
  });
}

Future<Uint8List> _draw(
  int width,
  int height,
  void Function(ui.Canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  paint(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<ByteData> _rgba(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      return (await image.toByteData())!;
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final transparent in [false, true]) {
    test(
      'square logo has transparent edges, source transparent: $transparent',
      () async {
        final output = await prepareSchoolLogo(
          await _logo(56, 56, transparent: transparent),
        );
        expect(output.lengthInBytes, lessThanOrEqualTo(schoolLogoMaxBytes));
        expect(schoolLogoMimeType(output), 'image/png');
        final codec = await ui.instantiateImageCodec(output);
        final frame = (await codec.getNextFrame()).image;
        try {
          expect((frame.width, frame.height), (56, 56));
          final pixels = (await frame.toByteData())!;
          expect(pixels.getUint8(3), 0);
          expect(pixels.getUint8((24 * 56 + 24) * 4 + 3), 255);
          final ink = (24 * 56 + 24) * 4;
          expect(pixels.getUint8(ink), 91);
          expect(pixels.getUint8(ink + 1), 91);
          expect(pixels.getUint8(ink + 2), 91);
        } finally {
          frame.dispose();
          codec.dispose();
        }
      },
    );
  }

  test('clears a color plate inside transparent corners', () async {
    final source = await _draw(56, 56, (canvas) {
      canvas.drawCircle(
        const ui.Offset(28, 28),
        26,
        ui.Paint()..color = const ui.Color(0xffc90000),
      );
      canvas.drawCircle(
        const ui.Offset(28, 28),
        26,
        ui.Paint()
          ..color = const ui.Color(0xffeeeeee)
          ..style = ui.PaintingStyle.stroke,
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(20, 20, 16, 16),
        ui.Paint()..color = const ui.Color(0xffffffff),
      );
    });
    final output = await prepareSchoolLogo(source);
    final rgba = await _rgba(output);
    expect(rgba.getUint8((28 * 56 + 2) * 4 + 3), 0);
    expect(rgba.getUint8((28 * 56 + 8) * 4 + 3), 0);
    expect(rgba.getUint8((28 * 56 + 28) * 4 + 3), 255);
    final reopened = await _rgba(await prepareSchoolLogo(output));
    expect(
      reopened.buffer.asUint8List(
        reopened.offsetInBytes,
        reopened.lengthInBytes,
      ),
      rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
    );
  });

  test(
    'preserves the white artwork inside a logo on a plain background',
    () async {
      final source = await _draw(56, 56, (canvas) {
        canvas.drawColor(const ui.Color(0xfffcfcfc), ui.BlendMode.src);
        canvas.drawRect(
          const ui.Rect.fromLTWH(12, 12, 32, 32),
          ui.Paint()..color = const ui.Color(0xff156041),
        );
        canvas.drawRect(
          const ui.Rect.fromLTWH(24, 24, 8, 8),
          ui.Paint()..color = const ui.Color(0xffffffff),
        );
      });
      final rgba = await _rgba(await prepareSchoolLogo(source));
      expect(rgba.getUint32(0), 0);
      expect(rgba.getUint32((28 * 56 + 28) * 4), 0xffffffff);
    },
  );

  test('keeps a multicolor background and converts it to grayscale', () async {
    final source = await _draw(56, 56, (canvas) {
      canvas.drawColor(const ui.Color(0xfff3c933), ui.BlendMode.src);
      canvas.drawRect(
        const ui.Rect.fromLTWH(28, 0, 28, 56),
        ui.Paint()..color = const ui.Color(0xff4449bd),
      );
    });
    final rgba = await _rgba(await prepareSchoolLogo(source));
    for (final x in [0, 55]) {
      final ink = x * 4;
      expect(rgba.getUint8(ink + 1), rgba.getUint8(ink));
      expect(rgba.getUint8(ink + 2), rgba.getUint8(ink));
      expect(rgba.getUint8(ink + 3), 255);
    }
  });

  test('rejects a rectangular logo and a file over the upload limit', () async {
    await expectLater(
      prepareSchoolLogo(await _logo(60, 56, transparent: false)),
      throwsA(
        isA<SchoolRegistrationException>().having(
          (error) => error.message,
          'message',
          contains('square'),
        ),
      ),
    );
    await expectLater(
      prepareSchoolLogo(Uint8List(schoolLogoSourceMaxBytes + 1)),
      throwsA(
        isA<SchoolRegistrationException>().having(
          (error) => error.message,
          'message',
          contains('20 MB'),
        ),
      ),
    );
  });
}
