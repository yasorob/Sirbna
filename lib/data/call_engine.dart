import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

enum EngineState { connected, failed }

/// The microphone could not be used.
class NoMicrophone implements Exception {
  const NoMicrophone();
}

/// Carries the sound of one call straight between two phones.
abstract class CallEngine {
  /// For the caller. Returns what the other phone needs to connect.
  Future<String> createOffer(List<Map<String, dynamic>> servers);

  /// For the person being called. Returns the answer for the caller.
  Future<String> acceptOffer(String offer, List<Map<String, dynamic>> servers);

  Future<void> setAnswer(String answer);

  Stream<EngineState> get states;

  void setMuted(bool muted);

  Future<void> setSpeaker(bool on);

  Future<void> dispose();
}

class WebRtcEngine implements CallEngine {
  final _states = StreamController<EngineState>.broadcast();
  final _output = RTCVideoRenderer();
  RTCPeerConnection? _peer;
  MediaStream? _microphone;

  @override
  Stream<EngineState> get states => _states.stream;

  Future<RTCPeerConnection> _open(List<Map<String, dynamic>> servers) async {
    final MediaStream microphone;
    try {
      microphone = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': false,
      });
    } on Object {
      throw const NoMicrophone();
    }
    _microphone = microphone;
    // A browser plays the other side only through an element on the page.
    if (kIsWeb) await _output.initialize();
    final peer = await createPeerConnection({'iceServers': servers});
    _peer = peer;
    for (final track in microphone.getAudioTracks()) {
      await peer.addTrack(track, microphone);
    }
    peer
      ..onTrack = (event) {
        if (kIsWeb && event.streams.isNotEmpty) {
          _output.srcObject = event.streams.first;
        }
      }
      ..onConnectionState = (state) {
        if (_states.isClosed) return;
        switch (state) {
          case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
            _states.add(EngineState.connected);
          case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
            _states.add(EngineState.failed);
          case _:
            break;
        }
      };
    return peer;
  }

  /// Collects the ways to reach this phone first, so that one message carries
  /// everything.
  Future<String> _describe(
    RTCPeerConnection peer,
    RTCSessionDescription local,
  ) async {
    final gathered = Completer<void>();
    peer.onIceGatheringState = (state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !gathered.isCompleted) {
        gathered.complete();
      }
    };
    await peer.setLocalDescription(local);
    await gathered.future
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    final full = await peer.getLocalDescription() ?? local;
    return jsonEncode({'type': full.type, 'sdp': full.sdp});
  }

  static RTCSessionDescription _parse(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    return RTCSessionDescription(
      json['sdp'] as String?,
      json['type'] as String?,
    );
  }

  @override
  Future<String> createOffer(List<Map<String, dynamic>> servers) async {
    final peer = await _open(servers);
    return _describe(peer, await peer.createOffer());
  }

  @override
  Future<String> acceptOffer(
    String offer,
    List<Map<String, dynamic>> servers,
  ) async {
    final peer = await _open(servers);
    await peer.setRemoteDescription(_parse(offer));
    return _describe(peer, await peer.createAnswer());
  }

  @override
  Future<void> setAnswer(String answer) async =>
      _peer?.setRemoteDescription(_parse(answer));

  @override
  void setMuted(bool muted) {
    for (final track in _microphone?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> setSpeaker(bool on) async {
    if (!kIsWeb) await Helper.setSpeakerphoneOn(on);
  }

  @override
  Future<void> dispose() async {
    await _states.close();
    final microphone = _microphone;
    if (microphone != null) {
      for (final track in microphone.getTracks()) {
        await track.stop();
      }
      await microphone.dispose();
    }
    await _peer?.close();
    if (kIsWeb && _peer != null) {
      _output.srcObject = null;
      await _output.dispose();
    }
  }
}
