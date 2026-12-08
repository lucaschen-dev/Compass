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
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (!transparent) {
    canvas.drawColor(const ui.Color(0xfffcfcfc), ui.BlendMode.src);
  }
  canvas.drawRect(
    const ui.Rect.fromLTWH(16, 16, 24, 24),
    ui.Paint()..color = const ui.Color(0xff345fa8),
  );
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
          expect(pixels.getUint8((24 * 56 + 24) * 4), 0x34);
        } finally {
          frame.dispose();
          codec.dispose();
        }
      },
    );
  }

  test('clears a color plate inside transparent corners', () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawCircle(
      const ui.Offset(28, 28),
      26,
      ui.Paint()..color = const ui.Color(0xffc90000),
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(20, 20, 16, 16),
      ui.Paint()..color = const ui.Color(0xffffffff),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(56, 56);
    final source = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final output = await prepareSchoolLogo(source.buffer.asUint8List());
    final codec = await ui.instantiateImageCodec(output);
    final rendered = (await codec.getNextFrame()).image;
    try {
      final rgba = (await rendered.toByteData())!;
      expect(rgba.getUint8((28 * 56 + 8) * 4 + 3), 0);
      expect(rgba.getUint8((28 * 56 + 28) * 4 + 3), 255);
    } finally {
      codec.dispose();
      rendered.dispose();
      image.dispose();
      picture.dispose();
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
