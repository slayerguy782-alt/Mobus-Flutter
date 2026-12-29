import 'package:flutter/material.dart';

import '../theme/mobus_theme.dart';

class MobusNavItem {
  const MobusNavItem({
    required this.label,
    required this.icon,
    this.activeIcon,
    this.badgeCount = 0,
    this.accentColor,
    this.alwaysHighlight = false,
  });

  final String label;
  final IconData icon;
  final IconData? activeIcon;
  final int badgeCount;
  final Color? accentColor;
  final bool alwaysHighlight;
}

/// Carbon-black bottom navigation bar matching the MôBus web app design
/// (red active icon/label with tiny dot indicator underneath + optional SOS/warning item).
class MobusBottomNav extends StatelessWidget {
  const MobusBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<MobusNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MobusColors.bgDark,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: List.generate(items.length, (index) {
              final item = items[index];
              final selected = index == currentIndex;
              final color = item.alwaysHighlight
                  ? (item.accentColor ?? MobusColors.red)
                  : selected
                      ? (item.accentColor ?? MobusColors.red)
                      : MobusColors.dim;
              final iconData =
                  selected ? (item.activeIcon ?? item.icon) : item.icon;

              return Expanded(
                child: InkWell(
                  onTap: () => onTap(index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 6,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(iconData, size: 19, color: color),
                            if (item.badgeCount > 0)
                              Positioned(
                                top: -5,
                                right: -8,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 15,
                                    minHeight: 15,
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: MobusColors.red,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${item.badgeCount}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      height: 1,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: (selected || item.alwaysHighlight)
                                ? FontWeight.w800
                                : FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: (selected && !item.alwaysHighlight) ? 4 : 0,
                          height: (selected && !item.alwaysHighlight) ? 4 : 0,
                          decoration: BoxDecoration(
                            color: item.accentColor ?? MobusColors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
