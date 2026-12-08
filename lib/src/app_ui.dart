import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'compass_backdrop.dart';
import 'school_logo.dart';
import 'school_demo.dart';

String shortSchoolName(DemoSchool school) => school.isRegistered
    ? school.name
    : school.name.replaceAll(' High School', '');

class CompassMark extends StatelessWidget {
  const CompassMark({super.key, this.size = 36});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Compass logo',
    child: CustomPaint(
      size: Size.square(size),
      painter: _CompassPainter(Theme.of(context).colorScheme.onSurface),
    ),
  );
}

class _CompassPainter extends CustomPainter {
  const _CompassPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * .042
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(Offset(unit * .5, unit * .5), unit * .42, paint);
    canvas.drawPath(
      Path()
        ..moveTo(unit * .69, unit * .28)
        ..lineTo(unit * .56, unit * .56)
        ..lineTo(unit * .31, unit * .72)
        ..lineTo(unit * .44, unit * .44)
        ..close(),
      paint,
    );
    canvas.drawLine(
      Offset(unit * .44, unit * .44),
      Offset(unit * .56, unit * .56),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CompassPainter oldDelegate) => oldDelegate.color != color;
}

class CompassWordmark extends StatelessWidget {
  const CompassWordmark({super.key, this.size = 30});
  final double size;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CompassMark(size: size * 1.25),
      SizedBox(width: size * .20),
      Text(
        'Compass',
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w400,
          fontVariations: const [FontVariation('wght', 350)],
          letterSpacing: -size * .035,
        ),
      ),
    ],
  );
}

class SchoolMark extends StatelessWidget {
  const SchoolMark({super.key, required this.school, this.size = 30})
    : circular = false;
  const SchoolMark.badge({super.key, required this.school, required this.size})
    : circular = true;

  final DemoSchool school;
  final double size;
  final bool circular;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = compassSchoolAccent(theme, school.brandColor);
    final mark = switch (school.id) {
      'alderline' => Icons.forest_outlined,
      'cedarbrook' => Icons.water_outlined,
      _ => Icons.school_outlined,
    };
    final glyph = Icon(
      mark,
      size: size * (circular ? .54 : .68),
      color: accent,
    );
    final logo = school.logoBytes;
    final radius = BorderRadius.circular(size * .3);
    final artwork = logo == null
        ? glyph
        : FutureBuilder<Uint8List>(
            future: schoolLogoArtwork(logo),
            builder: (context, snapshot) {
              final bytes = snapshot.data;
              return bytes == null
                  ? glyph
                  : Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => glyph,
                    );
            },
          );
    return Semantics(
      label: '${school.name} logo',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: school.brandColor == null
              ? colors.primaryContainer
              : Color.alphaBlend(accent.withValues(alpha: .14), colors.surface),
          shape: circular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circular ? null : radius,
        ),
        child: circular
            ? ClipOval(
                child: Padding(
                  padding: EdgeInsets.all(logo == null ? 0 : size * .145),
                  child: artwork,
                ),
              )
            : ClipRRect(borderRadius: radius, child: artwork),
      ),
    );
  }
}

class StudentAvatar extends StatelessWidget {
  const StudentAvatar({
    super.key,
    required this.name,
    this.photo,
    this.radius = 22,
    this.backgroundColor,
  });
  final String name;
  final String? photo;
  final double radius;
  final Color? backgroundColor;
  @override
  Widget build(BuildContext context) {
    Uint8List? data;
    try {
      if (photo != null) data = base64Decode(photo!);
    } catch (_) {}
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((s) => s.isEmpty ? '' : s[0])
        .join()
        .toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor:
          backgroundColor ?? Theme.of(context).colorScheme.surfaceContainerHigh,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      foregroundImage: data == null ? null : MemoryImage(data),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          fontWeight: FontWeight.w400,
          fontVariations: const [FontVariation('wght', 350)],
          fontSize: radius * .7,
        ),
      ),
    );
  }
}

class ContentColumn extends StatelessWidget {
  const ContentColumn({
    super.key,
    required this.children,
    this.maxWidth = 760,
    this.padding = const EdgeInsets.fromLTRB(24, 22, 24, 32),
  });
  final List<Widget> children;
  final double maxWidth;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

class CampusPageColumn extends StatelessWidget {
  const CampusPageColumn({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.contentWidth = double.infinity,
    this.bottomPadding = 84,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final double contentWidth;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.headlineLarge?.copyWith(
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation('wght', 600)],
    );
    return ContentColumn(
      maxWidth: 1120,
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        bottomPadding + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: contentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            key: const ValueKey('campus-page-title'),
                            style: titleStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      ...actions,
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const compassActionIconSize = 20.0;

class CompassGlass extends StatelessWidget {
  const CompassGlass({
    super.key,
    required this.child,
    this.radius = BorderRadius.zero,
    this.floating = false,
  });

  final Widget child;
  final BorderRadius radius;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final tint = colors.surfaceContainerLow;
    final highlight = Color.alphaBlend(
      Colors.white.withValues(alpha: dark ? .10 : .75),
      tint,
    );
    final glass = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        enabled: !highContrast,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: highContrast ? tint : null,
            gradient: highContrast
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      highlight.withValues(alpha: dark ? .85 : .79),
                      tint.withValues(alpha: dark ? .76 : .66),
                    ],
                  ),
            border: Border.all(
              color: highContrast
                  ? colors.outline
                  : Colors.white.withValues(alpha: dark ? .17 : .72),
              width: .7,
            ),
          ),
          child: child,
        ),
      ),
    );
    if (!floating || highContrast) return glass;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .30 : .13),
            offset: const Offset(0, 4),
            blurRadius: 18,
          ),
        ],
      ),
      child: glass,
    );
  }
}

InputDecoration compassSearchDecoration(BuildContext context, String hint) {
  final colors = Theme.of(context).colorScheme;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    prefixIcon: const Icon(CupertinoIcons.search, size: 18),
    prefixIconConstraints: const BoxConstraints(minWidth: 40),
    prefixIconColor: colors.onSurfaceVariant,
    filled: true,
    fillColor: colors.onSurface.withValues(alpha: .055),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(
        color: colors.onSurfaceVariant.withValues(alpha: .45),
      ),
    ),
  );
}

void showAppError(BuildContext context, Object error) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        error is String ? error : 'Could not save. Please try again.',
      ),
    ),
  );
}

Future<void> appSave(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) {
      showAppError(
        context,
        error is ArgumentError
            ? error.message.toString()
            : 'Could not save. Please try again.',
      );
    }
  }
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<String?> choosePhoto({
  bool avatar = false,
  int? maxBytes,
  int? width,
}) async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Image',
        extensions: ['jpg', 'jpeg', 'png', 'webp'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        uniformTypeIdentifiers: ['public.image'],
      ),
    ],
  );
  if (file == null) return null;
  if (await file.length() > 8 * 1024 * 1024) {
    throw ArgumentError('Choose an image smaller than 8 MB.');
  }
  final codec = await ui.instantiateImageCodec(
    await file.readAsBytes(),
    targetWidth: width ?? (avatar ? 320 : 960),
    allowUpscaling: false,
  );
  final frame = await codec.getNextFrame();
  final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.png);
  frame.image.dispose();
  codec.dispose();
  if (bytes == null ||
      bytes.lengthInBytes > (maxBytes ?? (avatar ? 700000 : 1400000))) {
    throw ArgumentError('Choose a smaller image.');
  }
  return base64Encode(bytes.buffer.asUint8List());
}

String relativeTime(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'Now';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} hr';
  return '${at.month}/${at.day}';
}
