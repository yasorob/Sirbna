import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/layout.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/motion.dart';

Future<void> openSos(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SosScreen()),
    );

enum _SosState { ready, sending, sent, failed }

/// Hold for three seconds to call the family for help. While the call is open,
/// this screen offers to cancel it.
class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) _send();
    });
  _SosState _state = _SosState.ready;
  bool _cancelling = false;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final store = StoreScope.read(context);
    setState(() => _state = _SosState.sending);
    try {
      unawaited(HapticFeedback.heavyImpact());
      await store.sendSos();
      if (mounted) setState(() => _state = _SosState.sent);
    } on Exception {
      if (mounted) setState(() => _state = _SosState.failed);
    }
    if (mounted) _hold.reset();
  }

  void _release() {
    if (_state != _SosState.sending && !_hold.isCompleted) _hold.reverse();
  }

  Future<void> _cancel() async {
    final store = StoreScope.read(context);
    final navigator = Navigator.of(context);
    setState(() => _cancelling = true);
    final done = await runOrExplain(context, store.cancelSos);
    if (!mounted) return;
    setState(() => _cancelling = false);
    if (done) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final open = StoreScope.of(context).mySos != null;
    return Scaffold(
      backgroundColor: SirbnaColors.fazaaSoft,
      appBar: AppBar(
        backgroundColor: SirbnaColors.fazaaSoft,
        foregroundColor: SirbnaColors.navy,
        title: Text(
          s.sosButton,
          style: const TextStyle(color: SirbnaColors.navy),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 24,
            vertical: isShort(context) ? 6 : 24,
          ),
          child: open ? _openCall(context) : _button(context),
        ),
      ),
    );
  }

  /// The picture above the words, or next to them on a phone's side.
  Widget _layOut(Widget picture, List<Widget> words) => isWide(context)
      ? Row(
          children: [
            Expanded(
              child: Center(child: FittedBox(child: picture)),
            ),
            const SizedBox(width: 24),
            Expanded(child: SpreadColumn(gap: 10, children: words)),
          ],
        )
      : SpreadColumn(children: [picture, ...words]);

  Widget _openCall(BuildContext context) {
    final s = S.of(context);
    return _layOut(
      const Halo(
        color: SirbnaColors.fazaa,
        radius: 78,
        child: SizedBox.square(
          dimension: 156,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.campaign_rounded,
              size: 84,
              color: SirbnaColors.fazaa,
            ),
          ),
        ),
      ),
      [
        _Message(s.sosSent),
        _Notice(s.sosSentNote),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: SirbnaColors.fazaa,
            foregroundColor: Colors.white,
          ),
          onPressed: _cancelling ? null : _cancel,
          child: Text(s.sosCancel),
        ),
        _Notice(s.sosCancelNote),
      ],
    );
  }

  Widget _button(BuildContext context) {
    final s = S.of(context);
    return _layOut(
        Semantics(
          button: true,
          label: s.sosSend,
          onTap: _state == _SosState.sending ? null : _send,
          // Counts while the finger is down, wherever it slides. A shaking hand
          // must not lose the call, and the page must not take it for a scroll.
          child: RawGestureDetector(
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
            },
            child: Listener(
            onPointerDown: (_) {
              if (_state == _SosState.sending) return;
              unawaited(HapticFeedback.mediumImpact());
              _hold.forward();
            },
            onPointerUp: (_) => _release(),
            onPointerCancel: (_) => _release(),
            child: Halo(
              color: SirbnaColors.fazaa,
              radius: 108,
              isOn: _state == _SosState.ready,
              child: SizedBox.square(
              dimension: 230,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedBuilder(
                    animation: _hold,
                    builder: (_, __) => CircularProgressIndicator(
                      value: _hold.value,
                      strokeWidth: 12,
                      strokeCap: StrokeCap.round,
                      color: SirbnaColors.gold,
                      backgroundColor: const Color(0x33BF4F38),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: SirbnaColors.fazaa,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.campaign_rounded,
                        size: 104,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
            ),
          ),
        ),
      [
        _Message(
          switch (_state) {
            _SosState.ready => s.sosHold,
            _SosState.sending => s.sosSending,
            _SosState.sent => s.sosSent,
            _SosState.failed => s.sosFailed,
          },
        ),
        _Notice(s.sosTrial),
        _Notice(s.sosNotPolice),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context)
            .textTheme
            .headlineSmall
            ?.copyWith(color: SirbnaColors.navy),
      );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context)
            .textTheme
            .bodyLarge
            ?.copyWith(color: SirbnaColors.navy),
      );
}
