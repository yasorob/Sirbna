import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../brand/flock_pattern.dart';
import '../brand/sirbna_logo.dart';
import '../data/codes.dart';
import '../data/family_repository.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/language_button.dart';
import '../widgets/layout.dart';

enum _Way { create, join, comeBack }

/// Three ways in: start a family, join one, or come back to it.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _myName = TextEditingController();
  final _family = TextEditingController();
  final _code = TextEditingController();
  _Way _way = _Way.create;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // The link in an invitation brings its code along.
    final invited = kIsWeb ? Uri.base.queryParameters['code'] : null;
    if (invited != null) {
      _way = _Way.join;
      _code.text = readCode(invited);
    }
  }

  @override
  void dispose() {
    _myName.dispose();
    _family.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    final store = StoreScope.read(context);
    final settings = AppScope.read(context);
    final s = S.of(context);
    final myName = _myName.text.trim();
    final family = _family.text.trim();
    final code = readCode(_code.text);
    // Either code works in either field.
    if (_way == _Way.join && code.length == returnCodeLength) {
      _way = _Way.comeBack;
    } else if (_way == _Way.comeBack && code.length == inviteCodeLength) {
      _way = _Way.join;
    }
    final missing = switch (_way) {
      _Way.create when myName.isEmpty || family.isEmpty => s.needNames,
      _Way.join when myName.isEmpty || code.isEmpty => s.needInvite,
      _Way.comeBack when code.isEmpty => s.needReturn,
      _ => null,
    };
    if (missing != null) {
      setState(() => _error = missing);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await switch (_way) {
        _Way.create => store.createFamily(family, myName),
        _Way.join => store.joinFamily(code, myName),
        _Way.comeBack => store.rejoinFamily(code),
      };
      settings.forgetKeptFamily();
    } on FamilyException catch (e) {
      if (e.error == FamilyError.badCode && code == settings.keptFamily?.code) {
        settings.forgetKeptFamily();
      }
      if (mounted) setState(() => _error = s.error(e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final removed = StoreScope.of(context).wasRemoved;
    final s = S.of(context);
    final wide = isWide(context);
    final logoAtRight = Directionality.of(context) == TextDirection.rtl;
    return TopBar(isDark: true, child: Scaffold(
      backgroundColor: context.palette.header,
      body: FlockPattern(
        gold: true,
        scale: 0.8,
        // The logo and the line under it.
        quiet: (size) => Rect.fromCenter(
          center: wide
              ? Offset(size.width * (logoAtRight ? 0.75 : 0.25), size.height / 2)
              : Offset(
                  size.width / 2,
                  MediaQuery.paddingOf(context).top + 160,
                ),
          width: 300,
          height: 240,
        ),
        child: SafeArea(
          child: wide
              ? Row(
                  children: [
                    Expanded(
                      child: SpreadColumn(
                        children: [
                          const LanguageButton(color: Colors.white),
                          _logo(s, 200),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: _form(s, removed),
                        ),
                      ),
                    ),
                  ],
                )
              : LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        const Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: LanguageButton(color: Colors.white),
                        ),
                        const SizedBox(height: 24),
                        _logo(s, 240),
                        const SizedBox(height: 40),
                      ],
                    ),
                    _form(s, removed),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ));
  }

  /// One tap back into the family this phone was the last to leave.
  Widget _kept(S s, ({String code, DateTime until, String name}) kept) {
    final text = Theme.of(context).textTheme;
    final days = (kept.until.difference(DateTime.now()).inHours / 24).ceil();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.soft,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.keptFamily(kept.name), style: text.titleMedium),
          Text(s.keptDays(days), style: text.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy
                ? null
                : () {
                    setState(() => _way = _Way.comeBack);
                    _code.text = kept.code;
                    _go();
                  },
            icon: const Icon(Icons.replay_rounded),
            label: Text(s.takeItBack),
          ),
        ],
      ),
    );
  }

  Widget _logo(S s, double width) => Column(
        children: [
          SirbnaLogo(
            width: width,
            pinColor: Colors.white,
            wordColor: Colors.white,
          ),
          const SizedBox(height: 24),
          Text(
            s.tagline,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.6,
            ),
          ),
        ],
      );

  Widget _form(S s, bool removed) {
    final text = Theme.of(context).textTheme;
    final limit = [LengthLimitingTextInputFormatter(40)];
    final error = _error;
    return Container(
      padding: const EdgeInsets.all(20),
      constraints: const BoxConstraints(maxWidth: 520),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (AppScope.of(context).keptFamily case final kept?) _kept(s, kept),
          if (removed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(s.movedAway, style: text.bodyMedium),
            ),
          for (final (way, label, icon) in [
            (_Way.create, s.newFamily, Icons.group_add_rounded),
            (_Way.join, s.haveInvite, Icons.mail_rounded),
            (_Way.comeBack, s.comingBack, Icons.replay_rounded),
          ])
            _WayTile(
              label: label,
              icon: icon,
              picked: way == _way,
              onTap: () => setState(() {
                _way = way;
                _error = null;
              }),
            ),
          const SizedBox(height: 8),
          if (_way != _Way.comeBack) ...[
            TextField(
              controller: _myName,
              textInputAction: TextInputAction.next,
              inputFormatters: limit,
              decoration: InputDecoration(labelText: s.yourName),
            ),
            const SizedBox(height: 12),
          ],
          if (_way == _Way.create)
            TextField(
              key: const ValueKey('family'),
              controller: _family,
              textInputAction: TextInputAction.done,
              inputFormatters: limit,
              onSubmitted: (_) => _go(),
              decoration: InputDecoration(labelText: s.familyName),
            )
          else
            TextField(
              key: const ValueKey('code'),
              controller: _code,
              textInputAction: TextInputAction.done,
              textDirection: TextDirection.ltr,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              // Room for a whole pasted invitation.
              inputFormatters: [LengthLimitingTextInputFormatter(600)],
              onSubmitted: (_) => _go(),
              decoration: InputDecoration(
                labelText:
                    _way == _Way.join ? s.inviteCode : s.returnCode,
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error,
                style: text.bodyMedium?.copyWith(color: context.palette.danger),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _go,
            child: Text(
              _busy
                  ? s.oneMoment
                  : switch (_way) {
                      _Way.create => s.startFlock,
                      _Way.join => s.joinFlock,
                      _Way.comeBack => s.returnToFlock,
                    },
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _way == _Way.comeBack ? s.returnNote : s.consentNote,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: context.palette.muted),
          ),
        ],
      ),
    );
  }
}

class _WayTile extends StatelessWidget {
  const _WayTile({
    required this.label,
    required this.icon,
    required this.picked,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: picked ? palette.soft : palette.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(icon, color: picked ? palette.accent : palette.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: picked ? palette.ink : palette.muted,
                        ),
                  ),
                ),
                Icon(
                  picked
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: picked ? palette.accent : palette.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
