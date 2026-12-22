import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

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

/// The bar at the bottom: four places to go, always named, and one red button
/// in the middle for what people came to do, like on the website.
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

  static const _height = 62.0;
  static const _rise = 16.0;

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
    final bar = DecoratedBox(
      decoration: const BoxDecoration(
        color: Hue.white,
        border: Border(top: BorderSide(color: Hue.hair)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1412232A),
            blurRadius: 20,
            offset: Offset(0, -6),
            spreadRadius: -10,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: SizedBox(
          height: _height,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Row(
                children: [
                  tab(0),
                  tab(1),
                  const SizedBox(width: 76),
                  tab(2),
                  tab(3),
                ],
              ),
              Positioned(
                top: -_rise,
                child: _Action(
                  item: action,
                  on: actionOn,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onAction();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return _RisenTaps(rise: _rise, width: 56, child: bar);
  }
}

/// The button stands out above the bar, where taps would go to the page
/// behind. Those on the button are handed to it.
class _RisenTaps extends SingleChildRenderObjectWidget {
  const _RisenTaps({
    required this.rise,
    required this.width,
    required super.child,
  });
  final double rise;
  final double width;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRisenTaps(rise, width);
}

class _RenderRisenTaps extends RenderProxyBox {
  _RenderRisenTaps(this.rise, this.width);
  final double rise;
  final double width;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final above =
        position.dy < 0 &&
        position.dy >= -rise &&
        (position.dx - size.width / 2).abs() <= width / 2;
    return super.hitTest(
      result,
      position: above ? Offset(size.width / 2, 1) : position,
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
        width: 76,
        child: Column(
          children: [
            AnimatedScale(
              scale: _down ? 0.92 : 1,
              duration: const Duration(milliseconds: 120),
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Hue.brand,
                  shape: BoxShape.circle,
                  // A white ring, so it reads as resting on the bar.
                  border: Border.all(color: Hue.white, width: 4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x40E12E2F),
                      blurRadius: 14,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(widget.item.icon, color: Colors.white, size: 26),
              ),
            ),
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
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: active ? 52 : 32,
              height: 30,
              decoration: BoxDecoration(
                color: active
                    ? Hue.brandSoft
                    : Hue.brandSoft.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                active ? item.selected : item.icon,
                size: 23,
                color: active ? Hue.link : Hue.muted,
              ),
            ),
            const SizedBox(height: 3),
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
      weight: active ? FontWeight.w700 : FontWeight.w500,
      color: active ? Hue.link : Hue.muted,
      height: 1.25,
    ),
  );
}
