import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:record/record.dart';

import 'voice_file.dart';

/// Records one voice note at a time.
class VoiceRecorder {
  /// Replaced in tests, which have no microphone.
  static VoiceRecorder Function() create = VoiceRecorder.new;

  static const longest = Duration(seconds: 90);

  AudioRecorder? _recorder;

  /// False when the person doesn't allow the microphone.
  Future<bool> start() async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) return false;
    // Every phone plays AAC. Some browsers only record Opus.
    final aac = await recorder.isEncoderSupported(AudioEncoder.aacLc);
    await recorder.start(
      RecordConfig(
        encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus,
        bitRate: 32000,
        sampleRate: aac ? 22050 : 48000,
        numChannels: 1,
      ),
      path: await newVoiceFile(),
    );
    return true;
  }

  Future<Uint8List?> stop() async {
    final path = await _recorder?.stop();
    if (path == null) return null;
    final bytes = await XFile(path).readAsBytes();
    await dropVoiceFile(path);
    return bytes.isEmpty ? null : bytes;
  }

  Future<void> cancel() async => _recorder?.cancel();

  Future<void> dispose() async => _recorder?.dispose();
}

/// Plays one voice note at a time, so that starting one stops the other.
class VoicePlayer extends ChangeNotifier {
  static VoicePlayer shared = VoicePlayer();

  AudioPlayer? _player;

  /// The message that is playing.
  int? playing;
  Duration position = Duration.zero;

  Future<void> toggle(int id, Uint8List bytes) async {
    final player = _player ??= AudioPlayer()
      ..onPlayerComplete.listen((_) => _ended())
      ..onPositionChanged.listen((at) {
        position = at;
        notifyListeners();
      });
    final wasPlaying = playing == id;
    await player.stop();
    _ended();
    if (wasPlaying) return;
    playing = id;
    notifyListeners();
    try {
      await player.play(BytesSource(bytes, mimeType: _type(bytes)));
    } on Object {
      _ended();
      rethrow;
    }
  }

  void _ended() {
    playing = null;
    position = Duration.zero;
    notifyListeners();
  }

  static String _type(Uint8List bytes) => switch (bytes) {
        [0x1A, 0x45, 0xDF, 0xA3, ...] => 'audio/webm',
        [0x4F, 0x67, 0x67, 0x53, ...] => 'audio/ogg',
        _ => 'audio/mp4',
      };
}
