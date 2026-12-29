import 'package:flutter/material.dart';

import '../app.dart';
import '../theme.dart';
import '../widgets/run_or_explain.dart';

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
    final open = StoreScope.of(context).mySos != null;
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
          child: SizedBox(
            width: double.infinity,
            child: open ? _openCall(context) : _button(context),
          ),
        ),
      ),
    );
  }

  Widget _openCall(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        const Icon(Icons.campaign_rounded, size: 110, color: Colors.white),
        const _Message('أرسلنا نداءك للعيلة'),
        const _Notice(
          'يشوفه اللي التطبيق شغّال عنده، ومعه مكانك. اتصل بأحد منهم كمان.',
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: SirbnaColors.danger,
          ),
          onPressed: _cancelling ? null : _cancel,
          child: const Text('أنا بخير، ألغِ النداء'),
        ),
        const _Notice('الإلغاء يوقفه عند الكل، ويوصلهم إنك بخير.'),
      ],
    );
  }

  Widget _button(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Semantics(
          button: true,
          label: 'أرسل نداء نجدة للعيلة',
          onTap: _state == _SosState.sending ? null : _send,
          child: GestureDetector(
            onTapDown: (_) {
              if (_state != _SosState.sending) _hold.forward();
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
                      strokeCap: StrokeCap.round,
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
        _Message(
          switch (_state) {
            _SosState.ready => 'اضغط ثلاث ثواني',
            _SosState.sending => 'نرسل الحين...',
            _SosState.sent => 'أرسلنا نداءك. اتصل بأحد كمان.',
            _SosState.failed => 'ما قدرنا نرسل. اتصل بأحد الحين.',
          },
        ),
        const _Notice(
          'نسخة تجريبية: النداء يوصل بس للي التطبيق شغّال عنده. لا تعتمد عليه لحاله.',
        ),
        const _Notice(
          'ما يتصل بالإسعاف ولا الشرطة. في الخطر، اتصل بالطوارئ أول.',
        ),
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
            ?.copyWith(color: Colors.white),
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
            ?.copyWith(color: Colors.white),
      );
}
