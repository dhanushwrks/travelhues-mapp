import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../hue/hue_kit.dart';
import 'nav_icons.dart';

class PillNavItem {
  const PillNavItem({required this.label, required this.icon});

  final String label;
  final NavGlyph icon;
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
    required this.action,
    required this.onAction,
    this.actionOn = false,
  });

  /// Four: two on each side of the button.
  final List<PillNavItem> items;

  /// -1: none of them.
  final int index;
  final ValueChanged<int> onSelected;
  final PillNavItem action;
  final VoidCallback onAction;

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
              tab(0),
              tab(1),
              Expanded(
                child: _Action(
                  item: action,
                  on: actionOn,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onAction();
                  },
                ),
              ),
              tab(2),
              tab(3),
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
    label: item.label,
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
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: NavIcon(
                  item.icon,
                  key: ValueKey(active),
                  color: active ? Hue.link : Hue.muted,
                  filled: active,
                ),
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
