import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/data/call_controller.dart';
import 'package:sirbna/data/call_engine.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/models.dart';

import 'fakes.dart';

void main() {
  late FakeRepository repository;
  late FakeEngine engine;
  late CallController calls;

  CallInfo info(
    String id,
    CallStatus status, {
    bool isIncoming = false,
    String? answer,
    Duration age = Duration.zero,
  }) =>
      CallInfo(
        id: id,
        callerId: isIncoming ? 'sara' : 'me',
        calleeId: isIncoming ? 'me' : 'sara',
        status: status,
        at: DateTime.now().subtract(age),
        isIncoming: isIncoming,
        offer: 'offer',
        answer: answer,
      );

  setUp(() {
    repository = FakeRepository();
    engine = FakeEngine();
    calls = CallController(
      repository: repository,
      newEngine: () => engine,
      ringTime: const Duration(milliseconds: 80),
      connectTime: const Duration(milliseconds: 80),
    )..start();
    repository.calls.add([]);
  });

  tearDown(() => calls.dispose());

  test('calling someone who answers', () async {
    await calls.call('sara');
    expect(calls.phase, CallPhase.outgoing);
    repository.calls.add([info('call', CallStatus.active, answer: 'hi')]);
    await pumpEventQueue();
    expect(calls.phase, CallPhase.connecting);
    expect(engine.answer, 'hi');
    engine.emit(EngineState.connected);
    await pumpEventQueue();
    expect(calls.phase, CallPhase.talking);

    await calls.hangUp();
    expect(calls.phase, CallPhase.over);
    expect(repository.ended, ['call']);
    expect(engine.disposed, isTrue);
  });

  test('nobody answers', () async {
    await calls.call('sara');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(calls.result, CallResult.noAnswer);
    expect(repository.ended, ['call']);
  });

  test('declined', () async {
    await calls.call('sara');
    repository.calls.add([info('call', CallStatus.declined)]);
    await pumpEventQueue();
    expect(calls.result, CallResult.declined);
  });

  test('busy', () async {
    repository.error = FamilyError.busy;
    await calls.call('sara');
    expect(calls.result, CallResult.busy);
  });

  test('no microphone', () async {
    engine.noMicrophone = true;
    await calls.call('sara');
    expect(calls.result, CallResult.noMicrophone);
  });

  test('picking up', () async {
    repository.calls.add([info('in', CallStatus.ringing, isIncoming: true)]);
    await pumpEventQueue();
    expect(calls.phase, CallPhase.incoming);
    expect(calls.otherId, 'sara');
    await calls.accept();
    expect(repository.answers, ['answer to offer']);
    engine.emit(EngineState.connected);
    await pumpEventQueue();
    expect(calls.phase, CallPhase.talking);
    repository.calls.add([info('in', CallStatus.ended, isIncoming: true)]);
    await pumpEventQueue();
    expect(calls.phase, CallPhase.over);
  });

  test('a network that blocks the call says so', () async {
    repository.calls.add([info('in', CallStatus.ringing, isIncoming: true)]);
    await pumpEventQueue();
    await calls.accept();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(calls.result, CallResult.failed);
    expect(repository.ended, ['in']);
  });

  test('a missed call is told once, and an old ring stays quiet', () async {
    final missed = <String>[];
    calls.missed.listen((c) => missed.add(c.id));
    repository.calls.add([
      info(
        'old',
        CallStatus.ringing,
        isIncoming: true,
        age: const Duration(minutes: 5),
      ),
      info('missed', CallStatus.missed, isIncoming: true),
    ]);
    await pumpEventQueue();
    repository.calls.add([info('missed', CallStatus.missed, isIncoming: true)]);
    await pumpEventQueue();
    expect(calls.phase, CallPhase.none);
    expect(missed, ['missed']);
  });
}
