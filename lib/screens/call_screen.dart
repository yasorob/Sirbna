import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app.dart';
import '../brand/flock_pattern.dart';
import '../brand/looks.dart';
import '../data/call_controller.dart';
import '../data/call_keeper.dart';
import '../data/family_repository.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';
import '../widgets/motion.dart';

/// A voice call, from ringing to its end. Closes itself.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  Timer? _clock;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    // A dark screen would stop the microphone.
    unawaited(_keepAwake(true));
  }

  @override
  void dispose() {
    _clock?.cancel();
    unawaited(_keepAwake(false));
    super.dispose();
  }

  static Future<void> _keepAwake(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } on Object {
      // The call still works.
    }
  }

  void _close(CallController calls) {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final calls = CallScope.of(context);
    final store = StoreScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    if (calls.phase == CallPhase.none) _close(calls);
    final other = store.memberById(calls.otherId);
    final index = store.members.indexWhere((m) => m.id == calls.otherId);
    final phone = other?.phone;
    final since = calls.connectedAt;
    final line = switch (calls.phase) {
      CallPhase.incoming => s.callHere,
      CallPhase.outgoing => s.calling,
      CallPhase.connecting => s.connecting,
      CallPhase.talking when since != null => callTime(DateTime.now().difference(since)),
      CallPhase.over => switch (calls.result) {
          CallResult.declined => s.callDeclined,
          CallResult.noAnswer => s.callNoAnswer,
          CallResult.failed => s.callFailed,
          CallResult.noMicrophone => s.callNoMic,
          CallResult.busy => s.error(FamilyError.busy),
          CallResult.offline => s.error(FamilyError.offline),
          _ => s.callEnded,
        },
      _ => '',
    };
    final over = calls.phase == CallPhase.over;
    // When the free way didn't work, the normal one is a tap away.
    final offerPhone = over &&
        phone != null &&
        calls.result != CallResult.ended &&
        calls.result != CallResult.declined;
    final small = isShort(context);
    final person = Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (other != null)
                      Halo(
                        color: SirbnaColors.tealLight,
                        radius: small ? 50 : 66,
                        isOn: calls.phase == CallPhase.incoming ||
                            calls.phase == CallPhase.outgoing ||
                            calls.phase == CallPhase.connecting,
                        child: CircleAvatar(
                        radius: small ? 50 : 66,
                        backgroundColor: Colors.white,
                        child: MemberAvatar(
                          member: other,
                          color: lookColor(other.color, index),
                          radius: small ? 45 : 60,
                        ),
                      ),
                      ),
                    SizedBox(height: small ? 8 : 20),
                    Text(
                      other?.name ?? '',
                      style: text.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      line,
                      textAlign: TextAlign.center,
                      style: text.bodyLarge
                          ?.copyWith(color: SirbnaColors.tealLight),
                    ),
                  ],
    );
    final controls = Narrow(
      width: 440,
      child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!over && calls.phase != CallPhase.incoming)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 22),
                        child: Text(
                          CallKeeper.isSupported ? s.callGoesOn : s.callStay,
                          textAlign: TextAlign.center,
                          style:
                              text.bodyMedium?.copyWith(color: Colors.white70),
                        ),
                      ),
                    if (offerPhone)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FilledButton.icon(
                          onPressed: () => openLink(context, phoneLink(phone)),
                          icon: const Icon(Icons.call_rounded),
                          label: Text(s.phoneCall),
                        ),
                      ),
                    if (over)
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: SirbnaColors.navy,
                        ),
                        onPressed: () {
                          _closing = true;
                          Navigator.of(context).pop();
                        },
                        child: Text(s.ok),
                      )
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: calls.phase == CallPhase.incoming
                            ? [
                                _Round(
                                  icon: Icons.call_end_rounded,
                                  label: s.decline,
                                  color: SirbnaColors.danger,
                                  onTap: calls.hangUp,
                                ),
                                _Round(
                                  icon: Icons.call_rounded,
                                  label: s.accept,
                                  color: SirbnaColors.teal,
                                  onTap: calls.accept,
                                ),
                              ]
                            : [
                                _Round(
                                  icon: calls.muted
                                      ? Icons.mic_off_rounded
                                      : Icons.mic_rounded,
                                  label: s.mute,
                                  isOn: calls.muted,
                                  onTap: calls.toggleMute,
                                ),
                                _Round(
                                  icon: Icons.call_end_rounded,
                                  label: s.hangUp,
                                  color: SirbnaColors.danger,
                                  onTap: calls.hangUp,
                                ),
                                _Round(
                                  icon: Icons.volume_up_rounded,
                                  label: s.speaker,
                                  isOn: calls.speaker,
                                  onTap: calls.toggleSpeaker,
                                ),
                              ],
                      ),
                  ],
      ),
    );
    return PopScope(
      // An answered call goes on behind the app. A ringing one needs an answer.
      canPop: calls.phase != CallPhase.incoming,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        _closing = true;
        if (!calls.isBusy) calls.close();
      },
      child: TopBar(isDark: true, child: Scaffold(
        backgroundColor: SirbnaColors.navy,
        body: FlockPattern(
          color: const Color(0xFF1B4360),
          scale: 0.8,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(child: Padding(
              padding: EdgeInsets.all(small ? 14 : 24),
              child: isWide(context)
                  ? Row(
                      children: [
                        Expanded(child: SpreadColumn(children: [person])),
                        const SizedBox(width: 16),
                        Expanded(child: SpreadColumn(children: [controls])),
                      ],
                    )
                  : Column(
                      children: [
                        const Spacer(),
                        person,
                        const Spacer(flex: 2),
                        controls,
                      ],
                    ),
                )),
                if (calls.isBusy && calls.phase != CallPhase.incoming)
                  PositionedDirectional(
                    top: 6,
                    start: 6,
                    child: IconButton(
                      tooltip: s.shrinkCall,
                      color: Colors.white,
                      iconSize: 34,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      )),
    );
  }
}

String callTime(Duration time) {
  final seconds = (time.inSeconds % 60).toString().padLeft(2, '0');
  return '${time.inMinutes.toString().padLeft(2, '0')}:$seconds';
}

/// A call that goes on while the person does something else in the app.
class CallBar extends StatefulWidget {
  const CallBar({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  State<CallBar> createState() => _CallBarState();
}

class _CallBarState extends State<CallBar> {
  late final Timer _clock = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calls = CallScope.of(context);
    final s = S.of(context);
    final name = StoreScope.of(context).memberById(calls.otherId)?.name ?? '';
    final since = calls.connectedAt;
    final style = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(color: Colors.white);
    return Material(
      color: SirbnaColors.tealDark,
      child: InkWell(
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
          child: Row(
            children: [
              const Icon(Icons.call_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  s.inCallWith(name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
              Text(
                since == null
                    ? s.calling
                    : callTime(DateTime.now().difference(since)),
                style: style,
              ),
              IconButton(
                tooltip: s.hangUp,
                color: Colors.white,
                icon: const Icon(Icons.call_end_rounded),
                onPressed: calls.hangUp,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = const Color(0xFF24506E),
    this.isOn = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final bool isOn;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          IconButton.filled(
            tooltip: label,
            style: IconButton.styleFrom(
              backgroundColor: isOn ? Colors.white : color,
              foregroundColor: isOn ? SirbnaColors.navy : Colors.white,
              minimumSize: const Size.square(70),
            ),
            iconSize: 32,
            icon: Icon(icon),
            onPressed: onTap,
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(color: Colors.white)),
        ],
      );
}
