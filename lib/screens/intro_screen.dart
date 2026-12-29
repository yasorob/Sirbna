import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/bird.dart';
import '../brand/flock_pattern.dart';
import '../brand/looks.dart';
import '../brand/sirbna_logo.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/language_button.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';

/// Three short pages the first time the app opens.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _pages = PageController();
  int _page = 0;

  static const _pictures = [_MapPicture(), _AskPicture(), _ChoicePicture()];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _finish() => AppScope.read(context).seenIntro = true;

  void _next() {
    if (_page == _pictures.length - 1) {
      _finish();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _content(BuildContext context, int i) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(36),
      child: ColoredBox(
        color: context.palette.header,
        child: FlockPattern(
          scale: 0.8,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _pictures[i],
              ),
            ),
          ),
        ),
      ),
    );
    final title = Text(
      s.intro[i].$1,
      textAlign: TextAlign.center,
      style: text.headlineSmall,
    );
    final words = Text(
      s.intro[i].$2,
      textAlign: TextAlign.center,
      style: text.bodyLarge?.copyWith(color: context.palette.muted),
    );
    if (isWide(context)) {
      return Row(
        children: [
          Expanded(child: picture),
          const SizedBox(width: 24),
          Expanded(child: SpreadColumn(children: [
            Column(children: [title, const SizedBox(height: 6), words]),
          ])),
        ],
      );
    }
    return Column(
      children: [
        Expanded(child: picture),
        const SizedBox(height: 26),
        title,
        const SizedBox(height: 6),
        SizedBox(height: 112, child: SingleChildScrollView(child: words)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const LanguageButton(),
                  TextButton(onPressed: _finish, child: Text(s.skip)),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _pictures.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _content(context, i),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pictures.length; i++)
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: i == _page ? 1 : 0.35,
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Bird(width: 26, color: context.palette.accent),
                    ),
                  ),
              ],
            ),
            Narrow(child: Padding(
              padding: isShort(context)
                  ? const EdgeInsets.fromLTRB(24, 2, 24, 8)
                  : const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: FilledButton(
                onPressed: _next,
                child: Text(_page == _pictures.length - 1 ? s.start : s.next),
              ),
            )),
          ],
        ),
      ),
    );
  }
}

class _MapPicture extends StatelessWidget {
  const _MapPicture();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget pin(String avatar, int color, String label) => MemberPin(
          mark: PersonMark(avatar: avatar, initials: '', size: 20),
          label: label,
          color: lookColors[color],
        );
    final names = s.placeIdeas;
    return SizedBox(
      width: 330,
      height: 330,
      child: Stack(
        children: [
          Positioned(left: 10, top: 0, child: pin('heart', 5, names[0].$2)),
          Positioned(right: 0, top: 70, child: pin('ball', 4, names[1].$2)),
          Positioned(left: 60, top: 150, child: pin('bird', 1, names[2].$2)),
        ],
      ),
    );
  }
}

class _AskPicture extends StatelessWidget {
  const _AskPicture();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget bubble(String text, Color color, Color ink, bool end) => Align(
          alignment: end
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 7),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(
              text,
              style: TextStyle(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
    return SizedBox(
      width: 280,
      child: Column(
        children: [
          bubble(s.whereAreYou, Colors.white, SirbnaColors.navy, false),
          bubble(s.quick('#home'), SirbnaColors.navy, Colors.white, true),
          bubble(s.quick('#road'), SirbnaColors.navy, Colors.white, true),
          bubble(s.quick('#safe'), SirbnaColors.gold, SirbnaColors.navy, false),
        ],
      ),
    );
  }
}

class _ChoicePicture extends StatelessWidget {
  const _ChoicePicture();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 250,
        height: 250,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SirbnaPin(height: 210, color: Colors.white),
            Positioned(
              right: 10,
              bottom: 30,
              child: CircleAvatar(
                radius: 34,
                backgroundColor: SirbnaColors.navy,
                child: Icon(Icons.pause_rounded, color: Colors.white, size: 40),
              ),
            ),
          ],
        ),
      );
}
