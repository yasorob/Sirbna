import 'package:flutter/material.dart';

import '../brand/sirbna_logo.dart';
import '../theme.dart';

typedef TabInfo = ({
  IconData icon,
  IconData selectedIcon,
  String label,
  int badge,
});

/// The tabs on a wide screen, where a bar at the bottom would take the height
/// that a phone on its side doesn't have.
class SideBar extends StatelessWidget {
  const SideBar({
    super.key,
    required this.tabs,
    required this.picked,
    required this.onPick,
  });

  final List<TabInfo> tabs;
  final int picked;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      child: SafeArea(
        child: SizedBox(
          width: 88,
          child: Column(
            children: [
              if (MediaQuery.sizeOf(context).height > 560)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: SirbnaPin(height: 52, color: palette.accent),
                ),
              for (final (i, tab) in tabs.indexed)
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 82),
                    child: _tab(context, tab, i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, TabInfo tab, int i) {
    final palette = context.palette;
    final on = i == picked;
    final color = on ? palette.accent : palette.muted;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => onPick(i),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 58,
                  height: 32,
                  decoration: BoxDecoration(
                    color: on
                        ? palette.picked
                        : palette.picked.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Badge.count(
                      count: tab.badge,
                      isLabelVisible: tab.badge > 0,
                      child: Icon(
                        on ? tab.selectedIcon : tab.icon,
                        color: color,
                        size: 25,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tab.label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: color,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
