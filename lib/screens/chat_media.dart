import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/voice.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/layout.dart';

/// What one photo may take. Smaller photos keep the free server free.
const _maxPhotoBytes = 260000;

Uint8List _shrink(Uint8List jpeg) {
  final whole = img.decodeImage(jpeg);
  if (whole == null) return jpeg;
  final upright = img.bakeOrientation(whole);
  for (final (side, quality) in [(1280, 68), (1100, 58), (900, 50), (700, 45)]) {
    final long = upright.width > upright.height ? upright.width : upright.height;
    final small = long <= side
        ? upright
        : upright.width > upright.height
            ? img.copyResize(upright, width: side)
            : img.copyResize(upright, height: side);
    final out = img.encodeJpg(small, quality: quality);
    if (out.length <= _maxPhotoBytes || side == 700) return out;
  }
  return jpeg;
}

/// Takes or picks a photo for the chat. Null when the person changed their
/// mind. Shows why when it can't be read.
Future<Uint8List?> pickChatPhoto(BuildContext context, ImageSource source) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 68,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    // The phone has usually done the work. A picture it left as it was, such
    // as a PNG, is made into a small JPEG here.
    final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (isJpeg && bytes.length <= _maxPhotoBytes) return bytes;
    // The system reads more kinds of pictures than the library does.
    var readable = bytes;
    if (!isJpeg) {
      final codec = await ui.instantiateImageCodec(bytes);
      final image = (await codec.getNextFrame()).image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      readable = png!.buffer.asUint8List();
    }
    return await compute(_shrink, readable);
  } on Object {
    messenger.showSnackBar(SnackBar(content: Text(s.photoFailed)));
    return null;
  }
}

/// Reads a photo or a voice note when it comes on the screen.
class _Fetched extends StatefulWidget {
  const _Fetched({
    super.key,
    required this.store,
    required this.id,
    required this.ink,
    required this.builder,
    required this.waiting,
  });

  final FamilyStore store;
  final int id;
  final Color ink;
  final Widget Function(Uint8List bytes) builder;
  final Widget waiting;

  @override
  State<_Fetched> createState() => _FetchedState();
}

class _FetchedState extends State<_Fetched> {
  Uint8List? _bytes;
  bool _gone = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final bytes = await widget.store.repository.media(widget.id);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _gone = bytes == null;
        _failed = false;
      });
    } on FamilyException {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) return widget.builder(bytes);
    if (!_gone && !_failed) return widget.waiting;
    final s = S.of(context);
    return InkWell(
      onTap: _failed ? _read : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          _failed ? s.mediaRetry : s.mediaGone,
          style: TextStyle(color: widget.ink, fontStyle: FontStyle.italic),
        ),
      ),
    );
  }
}

class PhotoContent extends StatelessWidget {
  const PhotoContent({
    super.key,
    required this.store,
    required this.id,
    required this.ink,
  });

  static const _width = 230.0;

  final FamilyStore store;
  final int id;
  final Color ink;

  @override
  Widget build(BuildContext context) => _Fetched(
        key: ValueKey(id),
        store: store,
        id: id,
        ink: ink,
        waiting: SizedBox(
          width: _width,
          height: 170,
          child: Center(child: CircularProgressIndicator(color: ink)),
        ),
        builder: (bytes) => Semantics(
          button: true,
          label: S.of(context).photo,
          child: GestureDetector(
            onTap: () => showPhoto(context, bytes),
            child: PhotoThumb(bytes: bytes),
          ),
        ),
      );
}

class PhotoThumb extends StatelessWidget {
  const PhotoThumb({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: PhotoContent._width,
              maxHeight: 300,
              minHeight: 60,
              minWidth: 90,
            ),
            child: Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
          ),
        ),
      );
}

/// The whole photo, to zoom into.
Future<void> showPhoto(BuildContext context, Uint8List bytes) {
  // Else the keyboard comes back by itself once the photo is closed.
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => TopBar(isDark: true, child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            // Else the page is only as large as the button.
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                maxScale: 5,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
              Align(
                alignment: AlignmentDirectional.topStart,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: IconButton(
                      tooltip: S.of(context).close,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
              ),
            ],
          ),
        )),
      ),
    );
}

String _length(int seconds) =>
    '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}';

class VoiceContent extends StatelessWidget {
  const VoiceContent({
    super.key,
    required this.store,
    required this.id,
    required this.seconds,
    required this.ink,
  });

  final FamilyStore store;
  final int id;
  final int seconds;
  final Color ink;

  Future<void> _toggle(BuildContext context, Uint8List bytes) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await VoicePlayer.shared.toggle(id, bytes);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(s.cantPlay)));
    }
  }

  @override
  Widget build(BuildContext context) => _Fetched(
        key: ValueKey(id),
        store: store,
        id: id,
        ink: ink,
        waiting: _bar(context, null),
        builder: (bytes) => _bar(context, bytes),
      );

  Widget _bar(BuildContext context, Uint8List? bytes) {
    final s = S.of(context);
    return ListenableBuilder(
      listenable: VoicePlayer.shared,
      builder: (context, _) {
        final player = VoicePlayer.shared;
        final on = player.playing == id;
        final part = on && seconds > 0
            ? (player.position.inMilliseconds / (seconds * 1000)).clamp(0.0, 1.0)
            : 0.0;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: on ? s.stop : s.play,
              color: ink,
              icon: Icon(
                on ? Icons.stop_circle_rounded : Icons.play_circle_rounded,
                size: 36,
              ),
              onPressed: bytes == null ? null : () => _toggle(context, bytes),
            ),
            Flexible(
              child: SizedBox(
                width: 130,
                height: 30,
                child: CustomPaint(
                  painter: _WavePainter(
                    id: id,
                    part: part,
                    ink: ink,
                    fromRight: Directionality.of(context) == TextDirection.rtl,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _length(on ? player.position.inSeconds : seconds),
              style: TextStyle(color: ink, fontWeight: FontWeight.w600),
            ),
          ],
        );
      },
    );
  }
}

/// A row of bars that fills as the note plays. The heights are only a look,
/// the same each time for the same note.
class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.id,
    required this.part,
    required this.ink,
    required this.fromRight,
  });

  final int id;
  final double part;
  final Color ink;
  final bool fromRight;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 6.0;
    final count = size.width ~/ step;
    for (var i = 0; i < count; i++) {
      final wild = ((id + 7) * (i + 3) * 2654435761) % 997 / 997;
      final height = size.height * (0.25 + 0.65 * wild);
      final x = (i + 0.5) * step;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(fromRight ? size.width - x : x, size.height / 2),
            width: 3,
            height: height,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = ink.withValues(alpha: i / count < part ? 1 : 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.part != part || old.ink != ink || old.id != id;
}

/// Takes the place of the text field while a voice note is recorded.
class RecordBar extends StatefulWidget {
  const RecordBar({super.key, required this.onDone});

  /// Null when it was cancelled, or couldn't start.
  final void Function(Uint8List? bytes, int seconds) onDone;

  @override
  State<RecordBar> createState() => _RecordBarState();
}

class _RecordBarState extends State<RecordBar> {
  final _recorder = VoiceRecorder.create();
  Timer? _timer;
  int _seconds = 0;
  bool _on = false;
  bool _over = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_over) unawaited(_recorder.cancel());
    unawaited(_recorder.dispose());
    super.dispose();
  }

  Future<void> _start() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    var on = false;
    try {
      on = await _recorder.start();
    } on Object {
      // Shown below, the same as not being allowed.
    }
    if (!mounted) return;
    if (!on) {
      messenger.showSnackBar(SnackBar(content: Text(s.voiceNoMic)));
      _over = true;
      widget.onDone(null, 0);
      return;
    }
    setState(() => _on = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _seconds++);
      if (_seconds >= VoiceRecorder.longest.inSeconds) unawaited(_finish());
    });
  }

  Future<void> _finish() async {
    if (_over || !_on) return;
    _over = true;
    _timer?.cancel();
    Uint8List? bytes;
    try {
      bytes = await _recorder.stop();
    } on Object {
      bytes = null;
    }
    // Under a second is a slip of the finger.
    if (mounted) widget.onDone(_seconds < 1 ? null : bytes, _seconds);
  }

  Future<void> _cancel() async {
    if (_over) return;
    _over = true;
    _timer?.cancel();
    await _recorder.cancel();
    if (mounted) widget.onDone(null, 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        IconButton(
          tooltip: s.cancel,
          color: palette.danger,
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: _cancel,
        ),
        const SizedBox(width: 4),
        Icon(Icons.mic_rounded, color: palette.danger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${s.recording} ${_length(_seconds)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(width: 16),
        IconButton.filled(
          tooltip: s.send,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(52),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(
            Icons.send_rounded,
            textDirection: TextDirection.ltr,
          ),
          onPressed: _on ? _finish : null,
        ),
      ],
    );
  }
}
