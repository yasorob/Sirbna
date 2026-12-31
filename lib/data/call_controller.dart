import 'dart:async';

import 'package:flutter/foundation.dart';

import 'call_engine.dart';
import 'family_repository.dart';
import 'models.dart';

enum CallPhase { none, outgoing, incoming, connecting, talking, over }

enum CallResult { ended, declined, noAnswer, failed, noMicrophone, busy, offline }

/// Runs one voice call at a time, from the first ring to hanging up.
class CallController extends ChangeNotifier {
  CallController({
    required this.repository,
    required this.newEngine,
    this.ringTime = const Duration(seconds: 40),
    this.connectTime = const Duration(seconds: 20),
  });

  final FamilyRepository repository;
  final CallEngine Function() newEngine;
  final Duration ringTime;
  final Duration connectTime;

  /// A missed call is only told when it is this fresh. Older ones are in [log].
  static const _news = Duration(days: 1);

  /// The calls of the last 30 days, the newest first, without the present one.
  List<CallInfo> get log => [
        for (final c in _log)
          if (c.id != _callId || !isBusy) c,
      ];
  List<CallInfo> _log = const [];

  /// Whether the microphone is open. The phone then has to know that a call is
  /// on, or it silences it behind another app. See call_keeper.dart.
  bool isOpen = false;

  int missedSince(DateTime? seen) => log
      .where(
        (c) =>
            c.outcome == CallOutcome.missed &&
            (seen == null || c.at.isAfter(seen)),
      )
      .length;

  StreamSubscription<List<CallInfo>>? _calls;
  StreamSubscription<EngineState>? _states;
  CallEngine? _engine;
  Timer? _timer;
  String? _callId;
  String? _offer;
  bool _answered = false;
  bool _first = true;
  bool _disposed = false;
  final _finished = <String>{};
  final _missed = StreamController<CallInfo>.broadcast();

  CallPhase phase = CallPhase.none;
  CallResult? result;

  /// Who is on the other side.
  String? otherId;
  DateTime? connectedAt;
  bool muted = false;
  bool speaker = false;

  /// Calls that nobody here picked up, also from while the app was closed.
  Stream<CallInfo> get missed => _missed.stream;

  bool get isBusy => phase != CallPhase.none && phase != CallPhase.over;

  void start() {
    _first = true;
    _calls ??= repository.watchCalls().listen(_onCalls);
  }

  Future<void> stop() async {
    await _calls?.cancel();
    _calls = null;
    if (isBusy) await hangUp();
    phase = CallPhase.none;
    _finished.clear();
  }

  void _set(CallPhase next) {
    phase = next;
    if (!_disposed) notifyListeners();
  }

  // From the server -----------------------------------------------------------

  void _onCalls(List<CallInfo> calls) {
    final first = _first;
    _first = false;
    _log = calls;
    for (final call in calls) {
      if (call.id == _callId) {
        _follow(call);
        continue;
      }
      if (_finished.contains(call.id)) continue;
      switch (call.status) {
        case CallStatus.ringing when call.isIncoming:
          final age = DateTime.now().difference(call.at);
          if (age > ringTime || isBusy || _callId != null) continue;
          _ringIn(call);
        case CallStatus.missed when call.isIncoming:
          _finished.add(call.id);
          if (DateTime.now().difference(call.at) < _news && !_missed.isClosed) {
            _missed.add(call);
          }
        case CallStatus.ringing || CallStatus.active when first:
          // Left over from before the app was closed. It keeps others from
          // calling, so it ends here.
          _finished.add(call.id);
          unawaited(_tell(() => repository.endCall(call.id)));
        case _:
          break;
      }
    }
    if (!_disposed) notifyListeners();
  }

  void _follow(CallInfo call) {
    switch (call.status) {
      case CallStatus.active:
        final answer = call.answer;
        if (!call.isIncoming && !_answered && answer != null) {
          _answered = true;
          _set(CallPhase.connecting);
          _limit(connectTime, CallResult.failed);
          unawaited(_apply(answer));
        }
      case CallStatus.declined:
        unawaited(
          _finish(call.isIncoming ? CallResult.ended : CallResult.declined),
        );
      case CallStatus.missed:
        _missed.add(call);
        unawaited(_finish(CallResult.ended));
      case CallStatus.ended:
        unawaited(_finish(CallResult.ended));
      case CallStatus.ringing:
        break;
    }
  }

  Future<void> _apply(String answer) async {
    try {
      await _engine?.setAnswer(answer);
    } on Object {
      await _finish(CallResult.failed, tell: true);
    }
  }

  void _ringIn(CallInfo call) {
    _begin(call.otherId);
    _callId = call.id;
    _offer = call.offer;
    _set(CallPhase.incoming);
    _limit(ringTime, CallResult.ended);
  }

  void _begin(String other) {
    otherId = other;
    result = null;
    connectedAt = null;
    muted = false;
    speaker = false;
    _answered = false;
  }

  // From the person -----------------------------------------------------------

  Future<void> call(String memberId) async {
    if (isBusy) return;
    _begin(memberId);
    _set(CallPhase.outgoing);
    final engine = _listenTo(newEngine());
    try {
      final offer = await engine.createOffer(await repository.iceServers());
      if (_engine != engine) return; // Hung up in the meantime.
      isOpen = true;
      notifyListeners();
      final id = await repository.startCall(memberId, offer);
      if (_engine != engine) {
        await _tell(() => repository.endCall(id));
        return;
      }
      _callId = id;
      _limit(ringTime, CallResult.noAnswer, tell: true);
    } on NoMicrophone {
      await _finish(CallResult.noMicrophone);
    } on FamilyException catch (e) {
      await _finish(
        switch (e.error) {
          FamilyError.busy => CallResult.busy,
          FamilyError.offline => CallResult.offline,
          _ => CallResult.failed,
        },
      );
    } on Object {
      await _finish(CallResult.failed);
    }
  }

  Future<void> accept() async {
    final id = _callId;
    final offer = _offer;
    if (phase != CallPhase.incoming || id == null || offer == null) return;
    _set(CallPhase.connecting);
    _limit(connectTime, CallResult.failed, tell: true);
    final engine = _listenTo(newEngine());
    try {
      final answer =
          await engine.acceptOffer(offer, await repository.iceServers());
      if (_engine != engine) return;
      isOpen = true;
      notifyListeners();
      await repository.answerCall(id, answer);
    } on NoMicrophone {
      await _finish(CallResult.noMicrophone, tell: true);
    } on Object {
      await _finish(CallResult.failed, tell: true);
    }
  }

  /// Declines, gives up or ends, depending on where the call is.
  Future<void> hangUp() => _finish(CallResult.ended, tell: true);

  void toggleMute() {
    muted = !muted;
    _engine?.setMuted(muted);
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    notifyListeners();
    await _engine?.setSpeaker(speaker);
  }

  /// Leaves the result screen.
  void close() {
    if (phase == CallPhase.over) _set(CallPhase.none);
  }

  // Inside --------------------------------------------------------------------

  CallEngine _listenTo(CallEngine engine) {
    _engine = engine;
    _states = engine.states.listen((state) {
      if (_engine != engine) return;
      switch (state) {
        case EngineState.connected:
          _timer?.cancel();
          connectedAt ??= DateTime.now();
          _set(CallPhase.talking);
        case EngineState.failed:
          unawaited(_finish(CallResult.failed, tell: true));
      }
    });
    return engine;
  }

  void _limit(Duration time, CallResult result, {bool tell = false}) {
    _timer?.cancel();
    _timer = Timer(time, () => unawaited(_finish(result, tell: tell)));
  }

  Future<void> _finish(CallResult why, {bool tell = false}) async {
    if (!isBusy) return;
    _timer?.cancel();
    final id = _callId;
    final engine = _engine;
    if (id != null) _finished.add(id);
    _callId = null;
    _offer = null;
    _engine = null;
    isOpen = false;
    result = why;
    _set(CallPhase.over);
    await _states?.cancel();
    if (engine != null) await engine.dispose();
    if (tell && id != null) await _tell(() => repository.endCall(id));
  }

  static Future<void> _tell(Future<void> Function() send) async {
    try {
      await send();
    } on FamilyException {
      // The other phone notices by itself after a while.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_calls?.cancel());
    unawaited(_states?.cancel());
    unawaited(_engine?.dispose());
    unawaited(_missed.close());
    super.dispose();
  }
}
