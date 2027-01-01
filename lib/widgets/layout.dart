import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A phone on its side, a tablet or a computer: things go side by side.
bool isWide(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= 560 && size.width > size.height * 1.1;
}

/// A phone on its side has little height, so titles take less of it.
bool isShort(BuildContext context) => MediaQuery.sizeOf(context).height < 480;

/// The one set of margins. Everything on a page starts on the same line, and so
/// does everything on a sheet.
abstract final class Gaps {
  static const page = EdgeInsets.fromLTRB(16, 16, 16, 32);
  static const sheet = EdgeInsets.fromLTRB(20, 24, 20, 20);

  /// Around a button that stays at the bottom.
  static const bar = EdgeInsets.fromLTRB(16, 12, 16, 16);
  static const sheetBar = EdgeInsets.fromLTRB(20, 12, 20, 16);
}

/// Lines on a sheet start where its title does, without a margin of their own.
class SheetLines extends StatelessWidget {
  const SheetLines({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListTileTheme.merge(
        contentPadding: EdgeInsets.zero,
        child: child,
      );
}

/// Keeps lines and buttons from stretching across a wide screen.
class Narrow extends StatelessWidget {
  const Narrow({super.key, this.width = 640, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: child,
        ),
      );
}

/// Spreads its lines over the height, and scrolls when they don't fit.
class SpreadColumn extends StatelessWidget {
  const SpreadColumn({super.key, required this.children, this.gap = 16});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: box.maxHeight,
              minWidth: box.maxWidth,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (i, child) in children.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                    child: child,
                  ),
              ],
            ),
          ),
        ),
      );
}

/// The phone's clock and battery lie on the page itself, without the gray strip
/// that Android would put behind them.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.isDark, required this.child});

  /// What is behind them is dark, so they have to be light.
  final bool isDark;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
          statusBarColor: Colors.transparent,
          systemStatusBarContrastEnforced: false,
          systemNavigationBarContrastEnforced: false,
        ),
        child: child,
      );
}
