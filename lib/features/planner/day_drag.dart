import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';

/// Where a dragged item lands: at position [at] of a day, itself not counted.
typedef DropSpot = ({int day, int at});

/// Moves items around the days of a trip with a finger. It finds the spot under
/// the finger, scrolls the page near its edges, and says where it was let go.
class DayDrag extends ChangeNotifier {
  DayDrag({required this.scroll, required this.dayKey, required this.onDrop});

  final ScrollController scroll;

  /// The key of a day's part of the page, its title included.
  final GlobalKey Function(int day) dayKey;
  final void Function(PlanItem item, DropSpot to) onDrop;

  /// The days on screen, set on each build.
  List<PlanDay> days = const [];

  PlanItem? item;
  DropSpot? spot;
  final _rows = <String, GlobalKey>{};
  Offset _finger = Offset.zero;
  Timer? _edge;

  GlobalKey rowKey(String id) => _rows.putIfAbsent(id, GlobalKey.new);

  DropSpot? spotOf(String id) {
    for (final d in days) {
      final at = d.items.indexWhere((i) => i.id == id);
      if (at >= 0) return (day: d.n, at: at);
    }
    return null;
  }

  /// Whether the line that marks the spot goes at position [at] of [day],
  /// counted without the dragged item. Not where it already is.
  bool marks(int day, int at) =>
      item != null && spot == (day: day, at: at) && spot != spotOf(item!.id);

  void start(PlanItem next) {
    HapticFeedback.mediumImpact();
    item = next;
    spot = spotOf(next.id);
    notifyListeners();
  }

  void move(Offset finger) {
    _finger = finger;
    _look();
    _edge ??= Timer.periodic(const Duration(milliseconds: 16), (_) => _nudge());
  }

  void end() {
    final (moved, to) = (item, spot);
    _stop();
    if (moved != null && to != null && to != spotOf(moved.id)) {
      HapticFeedback.selectionClick();
      onDrop(moved, to);
    }
  }

  /// One place up or down, onto the next day past either end. For screen readers.
  void step(PlanItem moved, int by) {
    final from = spotOf(moved.id);
    if (from == null) return;
    final d = days.indexWhere((x) => x.n == from.day);
    final at = from.at + by;
    if (at >= 0 && at < days[d].items.length) {
      onDrop(moved, (day: from.day, at: at));
    } else if (d + by >= 0 && d + by < days.length) {
      final next = days[d + by];
      onDrop(moved, (day: next.n, at: by > 0 ? 0 : next.items.length));
    }
  }

  void _stop() {
    _edge?.cancel();
    _edge = null;
    item = null;
    spot = null;
    notifyListeners();
  }

  Rect? _rect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _look() {
    final moved = item;
    if (moved == null) return;
    PlanDay? day;
    var near = double.infinity;
    for (final d in days) {
      final r = _rect(dayKey(d.n));
      if (r == null) continue;
      final gap = _finger.dy < r.top
          ? r.top - _finger.dy
          : _finger.dy > r.bottom
          ? _finger.dy - r.bottom
          : 0.0;
      if (gap < near) (day, near) = (d, gap);
    }
    if (day == null) return;
    var at = 0;
    for (final i in day.items) {
      if (i.id == moved.id) continue;
      final r = _rect(rowKey(i.id));
      if (r != null && r.center.dy < _finger.dy) at++;
    }
    final next = (day: day.n, at: at);
    if (next == spot) return;
    HapticFeedback.selectionClick();
    spot = next;
    notifyListeners();
  }

  /// Scrolls while the finger rests near the top or bottom of the page.
  void _nudge() {
    if (!scroll.hasClients) return;
    final view = scroll.position.context.notificationContext
        ?.findRenderObject();
    if (view is! RenderBox || !view.attached) return;
    const zone = 88.0;
    final top = view.localToGlobal(Offset.zero).dy;
    final bottom = top + view.size.height;
    final into = _finger.dy < top + zone
        ? _finger.dy - (top + zone)
        : _finger.dy > bottom - zone
        ? _finger.dy - (bottom - zone)
        : 0.0;
    if (into == 0) return;
    final p = scroll.position;
    final to = (p.pixels + (into / zone).clamp(-1, 1) * 11).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if (to == p.pixels) return;
    p.jumpTo(to);
    _look();
  }

  @override
  void dispose() {
    _edge?.cancel();
    super.dispose();
  }
}

/// An item that can be picked up: hold it anywhere, or pull its grip.
class DragRow extends StatefulWidget {
  const DragRow({
    super.key,
    required this.drag,
    required this.item,
    required this.onGrip,
    required this.child,
  });
  final DayDrag drag;
  final PlanItem item;

  /// A tap on the grip, for those who would rather pick a day from a list.
  final VoidCallback onGrip;
  final Widget child;

  @override
  State<DragRow> createState() => _DragRowState();
}

class _DragRowState extends State<DragRow> with AutomaticKeepAliveClientMixin {
  bool _held = false;

  /// The page may scroll the picked up row away; it has to live on until then.
  @override
  bool get wantKeepAlive => _held;

  void _hold(bool held) {
    if (!mounted) return;
    setState(() => _held = held);
    updateKeepAlive();
  }

  Widget _draggable({required bool grip, required Widget child}) {
    void start() {
      _hold(true);
      widget.drag.start(widget.item);
    }

    void end(DraggableDetails _) {
      widget.drag.end();
      _hold(false);
    }

    final width = MediaQuery.sizeOf(context).width - 48;
    Offset anchor(Draggable<Object> _, BuildContext _, Offset at) =>
        Offset(at.dx - 24, 30);
    final feedback = _Lifted(
      drag: widget.drag,
      item: widget.item,
      width: width,
    );
    void update(DragUpdateDetails d) => widget.drag.move(d.globalPosition);
    return grip
        ? Draggable<Object>(
            maxSimultaneousDrags: 1,
            dragAnchorStrategy: anchor,
            feedback: feedback,
            onDragStarted: start,
            onDragUpdate: update,
            onDragEnd: end,
            child: child,
          )
        : LongPressDraggable<Object>(
            maxSimultaneousDrags: 1,
            hapticFeedbackOnStart: false,
            dragAnchorStrategy: anchor,
            feedback: feedback,
            onDragStarted: start,
            onDragUpdate: update,
            onDragEnd: end,
            child: child,
          );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final title = shownTitle(widget.item.title);
    return KeyedSubtree(
      key: widget.drag.rowKey(widget.item.id),
      child: _draggable(
        grip: false,
        child: AnimatedOpacity(
          opacity: _held ? 0.35 : 1,
          duration: HueMotion.of(context),
          child: Row(
            children: [
              Expanded(child: widget.child),
              Semantics(
                button: true,
                label: 'Move $title',
                onTap: widget.onGrip,
                excludeSemantics: true,
                customSemanticsActions: {
                  const CustomSemanticsAction(label: 'Move up'): () =>
                      widget.drag.step(widget.item, -1),
                  const CustomSemanticsAction(label: 'Move down'): () =>
                      widget.drag.step(widget.item, 1),
                },
                child: _draggable(
                  grip: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onGrip,
                    child: SizedBox(
                      width: 34,
                      height: 48,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 20,
                          color: Hue.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card under the finger, with the day it would land on.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.drag, required this.item, required this.width});
  final DayDrag drag;
  final PlanItem item;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Material(
      color: Hue.white,
      elevation: 8,
      shadowColor: const Color(0x6612232A),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            KindMark(item.kind, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                shownTitle(item.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(14, weight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            ListenableBuilder(
              listenable: drag,
              builder: (_, _) => HueBadge(
                'Day ${drag.spot?.day ?? item.day}',
                bg: Hue.mint,
                fg: Hue.green,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The line that shows where a dragged item would go. It takes no room, so the
/// rows under the finger never jump.
class DropLine extends StatelessWidget {
  const DropLine({
    super.key,
    required this.drag,
    required this.day,
    required this.at,
    this.id = '',
  });
  final DayDrag drag;
  final int day;

  /// This line's place in the day, as it is now.
  final int at;

  /// The item under the line; none after the last.
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: drag,
    builder: (context, _) {
      final from = drag.item == null ? null : drag.spotOf(drag.item!.id);
      // Without the dragged item, everything after it is one place earlier.
      final here = from != null && from.day == day && from.at < at
          ? at - 1
          : at;
      final on = drag.item?.id != id && drag.marks(day, here);
      return SizedBox(
        height: 0,
        child: OverflowBox(
          maxHeight: 4,
          child: AnimatedOpacity(
            opacity: on ? 1 : 0,
            duration: HueMotion.of(context),
            child: Container(
              key: on ? const ValueKey('drop here') : null,
              height: 4,
              decoration: BoxDecoration(
                color: Hue.brand,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        ),
      );
    },
  );
}
