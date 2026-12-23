import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../hue/hue_kit.dart';
import 'nav_icons.dart';

class PillNavItem {
  const PillNavItem({required this.label, required this.icon, this.count = 0});

  final String label;
  final NavGlyph icon;

  /// What is still open there. 0 shows nothing.
  final int count;
}

/// The bar at the bottom: four places to go, always named, and one red button
/// in the middle for what people came to do. Thin lines and no boxes: only
/// colour and a light fill say where you are.
class PillNav extends StatelessWidget {
  const PillNav({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
    this.action,
    this.onAction,
    this.actionOn = false,
  });

  /// Half on each side of the button.
  final List<PillNavItem> items;

  /// -1: none of them.
  final int index;
  final ValueChanged<int> onSelected;

  /// Null: no button, only places to go.
  final PillNavItem? action;
  final VoidCallback? onAction;

  /// The button is itself the page that is open.
  final bool actionOn;

  static const _height = 60.0;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) => Expanded(
      child: _Tab(
        item: items[i],
        active: i == index,
        onTap: () {
          HapticFeedback.selectionClick();
          onSelected(i);
        },
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Hue.white,
        border: Border(top: BorderSide(color: Hue.hair)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: SizedBox(
          height: _height,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (action != null && i == items.length ~/ 2)
                  Expanded(
                    child: _Action(
                      item: action!,
                      on: actionOn,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onAction?.call();
                      },
                    ),
                  ),
                tab(i),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Action extends StatefulWidget {
  const _Action({required this.item, required this.on, required this.onTap});
  final PillNavItem item;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.on,
    label: widget.item.label,
    excludeSemantics: true,
    onTap: widget.onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: SizedBox(
        height: PillNav._height,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: _down ? 0.9 : 1,
              duration: const Duration(milliseconds: 120),
              child: Container(
                width: 46,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Hue.brand,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: NavIcon(
                  widget.item.icon,
                  color: Colors.white,
                  size: 22,
                  stroke: 1.9,
                ),
              ),
            ),
            const SizedBox(height: 2),
            _Label(widget.item.label, active: widget.on),
          ],
        ),
      ),
    ),
  );
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.active, required this.onTap});
  final PillNavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: active,
    label: item.count > 0 ? '${item.label}, ${item.count} open' : item.label,
    excludeSemantics: true,
    onTap: onTap,
    child: InkResponse(
      onTap: onTap,
      radius: 40,
      child: SizedBox(
        height: PillNav._height,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 30,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: NavIcon(
                      item.icon,
                      key: ValueKey(active),
                      color: active ? Hue.link : Hue.muted,
                      filled: active,
                    ),
                  ),
                  if (item.count > 0)
                    Positioned(
                      left: 15,
                      top: -1,
                      child: Container(
                        height: 17,
                        constraints: const BoxConstraints(minWidth: 17),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Hue.ink,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Hue.white, width: 1.5),
                        ),
                        child: Text(
                          item.count > 9 ? '9+' : '${item.count}',
                          textScaler: TextScaler.noScaling,
                          style: Hue.body(
                            10,
                            weight: FontWeight.w700,
                            color: Colors.white,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            _Label(item.label, active: active),
          ],
        ),
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text, {required this.active});
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.fade,
    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
    style: Hue.body(
      12,
      weight: active ? FontWeight.w600 : FontWeight.w500,
      color: active ? Hue.link : Hue.muted,
      height: 1.25,
    ),
  );
}
