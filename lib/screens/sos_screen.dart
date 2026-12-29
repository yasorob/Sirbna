import 'package:flutter/material.dart';

import '../app.dart';
import '../theme.dart';

enum _SosState { ready, sending, sent, failed }

/// Hold for three seconds, so that a pocket can't send it by accident.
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

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final store = StoreScope.read(context);
    final me = store.me;
    if (me == null) {
      setState(() => _state = _SosState.failed);
      return;
    }
    setState(() => _state = _SosState.sending);
    try {
      await store.repository.sendSos(me.position);
      if (mounted) setState(() => _state = _SosState.sent);
    } on Exception {
      if (mounted) setState(() => _state = _SosState.failed);
    }
  }

  void _release() {
    if (_state != _SosState.sending && !_hold.isCompleted) _hold.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final isDemo = StoreScope.of(context).repository.isDemo;
    final message = switch (_state) {
      _SosState.ready => 'اضغط ثلاث ثواني',
      _SosState.sending => 'نرسل الحين...',
      _SosState.sent => isDemo
          ? 'هذي تجربة. ما وصل تنبيه لأي أحد.'
          : 'أرسلنا مكانك لكل العيلة',
      _SosState.failed => 'ما قدرنا نرسل. اتصل بأحد الحين.',
    };
    return Scaffold(
      backgroundColor: SirbnaColors.danger,
      appBar: AppBar(
        backgroundColor: SirbnaColors.danger,
        foregroundColor: Colors.white,
        title: const Text('زر النجدة', style: TextStyle(color: Colors.white)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (isDemo)
                const _Notice(
                  'نسخة تجريبية: الزر ما ينبّه أحد. لا تعتمد عليه في حالة طوارئ.',
                ),
              Semantics(
                button: true,
                label: 'أرسل نداء نجدة للعيلة',
                onTap: _state == _SosState.ready ? _send : null,
                child: GestureDetector(
                  onTapDown: (_) {
                    if (_state == _SosState.ready) _hold.forward();
                  },
                  onTapUp: (_) => _release(),
                  onTapCancel: _release,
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
                            color: SirbnaColors.gold,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.sos,
                              size: 96,
                              color: SirbnaColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  height: 1.5,
                ),
              ),
              const _Notice(
                'يبلّغ العيلة بس، وما يتصل بالإسعاف ولا الشرطة. في الخطر، اتصل بالطوارئ أول.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.6),
    );
  }
}
