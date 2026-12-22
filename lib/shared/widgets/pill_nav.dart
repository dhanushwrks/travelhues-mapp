import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../hue/hue_kit.dart';

class PillNavItem {
  const PillNavItem({
    required this.label,
    required this.icon,
    required this.selected,
  });

  final String label;
  final IconData icon;
  final IconData selected;
}

/// Floating dark pill navigation. The active destination expands into a
/// brand-coloured capsule with its label; the rest stay as quiet icons.
class PillNav extends StatelessWidget {
  const PillNav({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
  });

  final List<PillNavItem> items;
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      // The same ground as the tab screens above it.
      color: Hue.ground,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              // Light with a hairline, like the bar on the website.
              color: Hue.white,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: Hue.line),
              boxShadow: ThShadows.soft,
            ),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  _PillItem(
                    item: items[i],
                    active: i == index,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelected(i);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PillItem extends StatelessWidget {
  const _PillItem({
    required this.item,
    required this.active,
    required this.onTap,
  });

  final PillNavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: active ? 3 : 1,
      child: Semantics(
        button: true,
        selected: active,
        label: item.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: active ? ThColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(26),
            ),
            alignment: Alignment.center,
            child: ClipRect(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      active ? item.selected : item.icon,
                      key: ValueKey(active),
                      size: 22,
                      color: active ? Colors.white : Hue.muted,
                    ),
                  ),
                  Flexible(
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      child: active
                          ? Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                item.label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.fade,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
