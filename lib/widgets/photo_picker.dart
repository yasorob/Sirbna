import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../brand/flock_pattern.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import 'layout.dart';

/// Takes or picks a photo and lets the person frame it. Returns a small square
/// JPEG, or null when they changed their mind.
Future<Uint8List?> pickPhoto(BuildContext context) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  // A phone's browser offers its camera by itself.
  final source = kIsWeb
      ? ImageSource.gallery
      : await showModalBottomSheet<ImageSource>(
          context: context,
          isScrollControlled: true,
          builder: (context) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Column(
                children: [
                  for (final (source, icon, label) in [
                    (
                      ImageSource.camera,
                      Icons.photo_camera_rounded,
                      s.takePhoto,
                    ),
                    (
                      ImageSource.gallery,
                      Icons.photo_library_rounded,
                      s.fromGallery,
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context, source),
                        icon: Icon(icon, color: context.palette.accent),
                        label: Text(label),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
  if (source == null) return null;
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1400,
      maxHeight: 1400,
      imageQuality: 92,
      preferredCameraDevice: CameraDevice.front,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final image = (await codec.getNextFrame()).image;
    return await navigator.push(
      MaterialPageRoute<Uint8List>(
        fullscreenDialog: true,
        builder: (_) => PhotoFrameScreen(image: image),
      ),
    );
  } on Object {
    // No permission, no camera, or a file that isn't a picture.
    messenger.showSnackBar(SnackBar(content: Text(s.photoFailed)));
    return null;
  }
}

/// Moves and zooms a photo under a circle.
class PhotoFrameScreen extends StatefulWidget {
  const PhotoFrameScreen({super.key, required this.image});

  final ui.Image image;

  @override
  State<PhotoFrameScreen> createState() => _PhotoFrameScreenState();
}

class _PhotoFrameScreenState extends State<PhotoFrameScreen> {
  /// What the server keeps. See supabase/migrations.
  static const _pixels = 320;
  static const _maxBytes = 88000;

  var _view = TransformationController();
  double _side = 0;
  bool _saving = false;

  @override
  void dispose() {
    _view.dispose();
    widget.image.dispose();
    super.dispose();
  }

  /// How many points one pixel of the photo takes when it just fills the frame.
  double get _fit {
    final image = widget.image;
    final short = image.width < image.height ? image.width : image.height;
    return _side / short;
  }

  void _resize(double side) {
    if (side == _side) return;
    _side = side;
    // A new one, because the old one's viewer can't change while building.
    final old = _view;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _view = TransformationController(
      Matrix4.translationValues(
        (side - widget.image.width * _fit) / 2,
        (side - widget.image.height * _fit) / 2,
        0,
      ),
    );
  }

  Future<void> _done() async {
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final corner = _view.toScene(Offset.zero) / _fit;
    final shown = _side / _view.value.getMaxScaleOnAxis() / _fit;
    const frame = Rect.fromLTWH(0, 0, _pixels * 1.0, _pixels * 1.0);
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawRect(frame, Paint()..color = Colors.white)
      ..drawImageRect(
        widget.image,
        corner & Size.square(shown),
        frame,
        Paint()..filterQuality = FilterQuality.medium,
      );
    final small = await recorder.endRecording().toImage(_pixels, _pixels);
    final pixels = await small.toByteData();
    small.dispose();
    if (pixels == null) return navigator.pop();
    final picture = img.Image.fromBytes(
      width: _pixels,
      height: _pixels,
      bytes: pixels.buffer,
      numChannels: 4,
    );
    var jpeg = img.encodeJpg(picture, quality: 84);
    if (jpeg.length > _maxBytes) jpeg = img.encodeJpg(picture, quality: 60);
    if (mounted) navigator.pop(jpeg);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final wide = isWide(context);
    final frame = LayoutBuilder(
      builder: (context, box) {
        _resize((box.biggest.shortestSide - 32).clamp(120, 460));
        return Center(
          child: SizedBox.square(
            dimension: _side,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: InteractiveViewer(
                    key: ObjectKey(_view),
                    transformationController: _view,
                    constrained: false,
                    minScale: 1,
                    maxScale: 5,
                    child: RawImage(
                      image: widget.image,
                      width: widget.image.width * _fit,
                      height: widget.image.height * _fit,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                ),
                const IgnorePointer(child: CustomPaint(painter: _Ring())),
              ],
            ),
          ),
        );
      },
    );
    final words = [
      Text(
        s.framePhoto,
        textAlign: TextAlign.center,
        style: text.titleLarge?.copyWith(color: Colors.white),
      ),
      Text(
        s.framePhotoNote,
        textAlign: TextAlign.center,
        style: text.bodyMedium?.copyWith(color: SirbnaColors.tealLight),
      ),
    ];
    final buttons = [
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: SirbnaColors.navy,
        ),
        onPressed: _saving ? null : _done,
        child: Text(_saving ? s.oneMoment : s.usePhoto),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        onPressed: () => Navigator.pop(context),
        child: Text(s.cancel),
      ),
    ];
    return TopBar(isDark: true, child: Scaffold(
      backgroundColor: SirbnaColors.navy,
      body: FlockPattern(
        color: const Color(0xFF1B4360),
        scale: 0.8,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: wide
                ? Row(
                    children: [
                      Expanded(child: frame),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                ...words,
                                const SizedBox(height: 24),
                                ...buttons,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      const SizedBox(height: 12),
                      ...words,
                      Expanded(child: frame),
                      ...buttons,
                    ],
                  ),
          ),
        ),
      ),
    ));
  }
}

/// Dims what falls outside the circle.
class _Ring extends CustomPainter {
  const _Ring();

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - 6,
    );
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRRect(
            RRect.fromRectAndRadius(
              Offset.zero & size,
              const Radius.circular(24),
            ),
          )
          ..addOval(circle),
        Paint()..color = const Color(0xB312304A),
      )
      ..drawOval(
        circle,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}
