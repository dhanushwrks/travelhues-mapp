import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'attachments.dart' show hueField;
import 'planner_models.dart';
import 'planner_repository.dart';

const _icons = {
  'Documents': Icons.badge_outlined,
  'Clothes': Icons.checkroom_rounded,
  'Toiletries': Icons.soap_outlined,
  'Electronics': Icons.power_outlined,
  'Health': Icons.medical_services_outlined,
  'Kids': Icons.child_friendly_outlined,
  'Other': Icons.backpack_outlined,
};

/// What people add themselves comes first: right under the field, where they
/// see it land.
List<String> _ordered(List<String> groups) => [
  for (final g in groups)
    if (g == 'Other') g,
  for (final g in groups)
    if (g != 'Other') g,
];

String _name(String group) => group == 'Other' ? 'My things' : group;

/// "hat, camera, book" typed at once is three things. Commas and new lines
/// only: "salt and pepper" stays together.
List<String> packingWords(String typed) => [
  for (final part in typed.split(RegExp(r'[,\n]')))
    if (part.trim().isNotEmpty) part.trim(),
];

/// The way in from a trip: how much is packed.
class PackingCard extends ConsumerWidget {
  const PackingCard({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(packingProvider(planId)).asData?.value;
    final total = list?.items.length ?? 0;
    final packed = list?.packed ?? 0;
    return HueCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push('/trips/plan/$planId/packing'),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Hue.mint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.luggage_rounded, color: Hue.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Packing list',
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  list == null
                      ? 'Your own list to tick off'
                      : total == 0
                      ? 'Make your own list and tick it off'
                      : packed == total
                      ? 'All $total packed'
                      : '$packed of $total packed',
                  style: Hue.body(13, color: Hue.muted),
                ),
                if (total > 0) ...[
                  const SizedBox(height: 8),
                  HueProgress(packed / total, fill: Hue.green),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, color: Hue.muted),
        ],
      ),
    );
  }
}

/// What you pack for a trip: your own list, seen by nobody else on it.
class PackingScreen extends ConsumerStatefulWidget {
  const PackingScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<PackingScreen> createState() => _PackingScreenState();
}

class _PackingScreenState extends ConsumerState<PackingScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;

  /// The group the next things go to. Empty: where they belong.
  String _into = '';
  bool _hidePacked = false;

  /// Folded groups; worked out once, when the list is there.
  Set<String>? _closed;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  PackingController get _list =>
      ref.read(packingProvider(widget.planId).notifier);

  Future<bool> _run(Future<void> Function() call) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await call();
      return true;
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addTyped(PackingList list) async {
    final words = packingWords(_text.text);
    if (words.isEmpty) return _focus.requestFocus();
    // A thing we know goes where it belongs.
    final known = {for (final i in list.ideas) i.title.toLowerCase(): i.group};
    final done = await _run(
      () => _list.add([
        for (final w in words)
          (
            title: w,
            group: _into.isNotEmpty ? _into : known[w.toLowerCase()] ?? 'Other',
          ),
      ]),
    );
    if (!done || !mounted) return;
    _text.clear();
    // Ready for the next one.
    _focus.requestFocus();
  }

  Future<void> _tick(PackingItem item) async {
    HapticFeedback.selectionClick();
    try {
      await _list.tick(item.id, !item.packed);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _remove(PackingItem item) async {
    final done = await _run(() => _list.remove(item.id));
    if (!done || !mounted) return;
    hueToast(
      context,
      'Removed: ${item.title}',
      action: 'Undo',
      onAction: () => _run(
        () => _list.add([
          (title: item.title, group: item.group),
        ], packed: item.packed),
      ),
    );
  }

  Future<void> _edit(PackingItem item, List<String> groups) async {
    final change = await showHueSheet<_Change>(
      context,
      title: 'Change this',
      builder: (_, _) => _EditItem(item: item, groups: groups),
    );
    if (change == null || !mounted) return;
    if (change.remove) return _remove(item);
    if (change.title == item.title && change.group == item.group) return;
    await _run(
      () => _list.edit(item.id, title: change.title, group: change.group),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(packingProvider(widget.planId));
    final list = async.asData?.value;
    return HuePage(
      title: 'Packing list',
      sub: 'Your own list. Nobody else on the trip sees it.',
      back: true,
      onBack: () => context.canPop()
          ? context.pop()
          : context.go('/trips/plan/${widget.planId}'),
      onRefresh: () async => ref.invalidate(packingProvider(widget.planId)),
      // Under the thumb, however long the list is.
      footer: list == null ? null : _addBar(list),
      children: async.when(
        // A refresh keeps the list on screen.
        skipLoadingOnRefresh: true,
        loading: () => const [HueLoading(height: 260)],
        error: (e, _) => [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(packingProvider(widget.planId)),
          ),
        ],
        data: _body,
      ),
    );
  }

  Widget _addBar(PackingList list) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_into.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Icon(_icons[_into], size: 18, color: Hue.link),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Adding to ${_name(_into)}',
                  style: Hue.body(13, weight: FontWeight.w600),
                ),
              ),
              InkResponse(
                onTap: () => setState(() => _into = ''),
                radius: 22,
                child: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: Hue.muted,
                  semanticLabel: 'Not to this group',
                ),
              ),
            ],
          ),
        ),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              // The keyboard stays open for the next thing.
              onEditingComplete: () {},
              onSubmitted: (_) => _addTyped(list),
              style: Hue.body(15),
              decoration: hueField('Add: hat, camera, book'),
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filled(
            tooltip: 'Add to the list',
            onPressed: _busy ? null : () => _addTyped(list),
            style: IconButton.styleFrom(
              backgroundColor: Hue.brand,
              minimumSize: const Size(52, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.add_rounded, color: Colors.white),
          ),
        ],
      ),
    ],
  );

  List<Widget> _body(PackingList list) {
    final items = list.items;
    if (items.isEmpty) {
      return [
        _Start(
          list: list,
          busy: _busy,
          onIdeas: () => _run(() => _list.add(list.ideas)),
          onCopy: (id) => _run(() => _list.copy(id)),
        ),
      ];
    }
    final groups = {
      for (final g in _ordered(list.groups))
        if ([
              for (final i in items)
                if (i.group == g) i,
            ]
            case final own when own.isNotEmpty)
          g: own,
    };
    // What was packed before today starts folded; ticking never folds a group
    // away under the finger.
    _closed ??= {
      for (final e in groups.entries)
        if (e.value.every((i) => i.packed) && groups.length > 1) e.key,
    };
    final all = list.packed == items.length;
    final other = [
      for (final idea in list.ideas)
        if (!groups.containsKey(idea.group)) idea,
    ];
    return [
      _Progress(
        packed: list.packed,
        total: items.length,
        hidden: _hidePacked,
        busy: _busy,
        onHide: () => setState(() => _hidePacked = !_hidePacked),
        onUnpack: () => _run(_list.unpack),
      ),
      for (final MapEntry(key: group, value: own) in groups.entries)
        if (!_hidePacked || all || own.any((i) => !i.packed))
          _Group(
            key: ValueKey(group),
            group: group,
            items: own,
            ideas: [
              for (final idea in list.ideas)
                if (idea.group == group) idea,
            ],
            open: !_closed!.contains(group),
            hidePacked: _hidePacked && !all,
            busy: _busy,
            onOpen: () => setState(
              () => _closed!.contains(group)
                  ? _closed!.remove(group)
                  : _closed!.add(group),
            ),
            onAdd: () {
              setState(() {
                _into = group;
                _closed!.remove(group);
              });
              _focus.requestFocus();
            },
            onIdea: (idea) => _run(() => _list.add([idea])),
            onTick: _tick,
            onRemove: _remove,
            onEdit: (item) => _edit(item, list.groups),
          ),
      if (other.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HueSectionHeader('Forgot something?'),
            const SizedBox(height: 10),
            _Ideas(
              ideas: other,
              onAdd: _busy ? null : (idea) => _run(() => _list.add([idea])),
            ),
          ],
        ),
    ];
  }
}

/// How far you are, and the two things to do about the whole list.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.packed,
    required this.total,
    required this.hidden,
    required this.busy,
    required this.onHide,
    required this.onUnpack,
  });
  final int packed;
  final int total;
  final bool hidden;
  final bool busy;
  final VoidCallback onHide;
  final VoidCallback onUnpack;

  @override
  Widget build(BuildContext context) {
    final all = packed == total;
    return HueCard(
      color: all ? Hue.mint : Hue.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 58,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: packed / total),
                      duration: HueMotion.of(context, HueMotion.soft),
                      curve: HueMotion.curve,
                      builder: (_, at, _) => CircularProgressIndicator(
                        value: at,
                        strokeWidth: 6,
                        strokeCap: StrokeCap.round,
                        color: Hue.green,
                        backgroundColor: all ? Hue.white : Hue.sand,
                      ),
                    ),
                    Icon(
                      all ? Icons.check_rounded : Icons.luggage_rounded,
                      color: Hue.green,
                      size: 24,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      all
                          ? 'All packed. Have a good trip!'
                          : '$packed of $total packed',
                      style: Hue.display(20, color: all ? Hue.green : Hue.ink),
                    ),
                    if (!all)
                      Text(
                        '${total - packed} to go',
                        style: Hue.body(14, color: Hue.muted),
                      ),
                  ],
                ),
              ),
              if (packed > 0 && !all)
                TextButton(
                  onPressed: onHide,
                  style: TextButton.styleFrom(
                    foregroundColor: Hue.link,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    hidden ? 'Show packed' : 'Hide packed',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w600,
                      color: Hue.link,
                    ),
                  ),
                ),
            ],
          ),
          if (all) ...[
            const SizedBox(height: 14),
            HueButton(
              'Untick all for the way home',
              secondary: true,
              onPressed: busy ? null : onUnpack,
            ),
          ],
        ],
      ),
    );
  }
}

/// One part of the bag. Its head folds it, and adds to it.
class _Group extends StatelessWidget {
  const _Group({
    super.key,
    required this.group,
    required this.items,
    required this.ideas,
    required this.open,
    required this.hidePacked,
    required this.busy,
    required this.onOpen,
    required this.onAdd,
    required this.onIdea,
    required this.onTick,
    required this.onRemove,
    required this.onEdit,
  });
  final String group;
  final List<PackingItem> items;
  final List<PackingIdea> ideas;
  final bool open;
  final bool hidePacked;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onAdd;
  final ValueChanged<PackingIdea> onIdea;
  final ValueChanged<PackingItem> onTick;
  final ValueChanged<PackingItem> onRemove;
  final ValueChanged<PackingItem> onEdit;

  @override
  Widget build(BuildContext context) {
    final packed = items.where((i) => i.packed).length;
    final done = packed == items.length;
    final shown = [
      for (final i in items)
        if (!hidePacked || !i.packed) i,
    ];
    return HueCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  expanded: open,
                  child: InkWell(
                    onTap: onOpen,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                      child: Row(
                        children: [
                          AnimatedContainer(
                            duration: HueMotion.of(context),
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: done ? Hue.mint : Hue.ground,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              done ? Icons.check_rounded : _icons[group],
                              size: 20,
                              color: done ? Hue.green : Hue.ink2,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _name(group),
                                  style: Hue.body(16, weight: FontWeight.w700),
                                ),
                                Text(
                                  done
                                      ? 'All ${items.length} in the bag'
                                      : '$packed of ${items.length}',
                                  style: Hue.body(
                                    13,
                                    color: done ? Hue.green : Hue.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedRotation(
                            turns: open ? 0.5 : 0,
                            duration: HueMotion.of(context),
                            child: const Icon(
                              Icons.expand_more_rounded,
                              color: Hue.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Add to ${_name(group)}',
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, color: Hue.link),
              ),
              const SizedBox(width: 6),
            ],
          ),
          AnimatedSize(
            duration: HueMotion.of(context, HueMotion.soft),
            curve: HueMotion.curve,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in shown) ...[
                        const Divider(height: 1, color: Hue.hair),
                        _Row(
                          key: ValueKey(item.id),
                          item: item,
                          onTick: () => onTick(item),
                          onRemove: () => onRemove(item),
                          onEdit: () => onEdit(item),
                        ),
                      ],
                      if (ideas.isNotEmpty) ...[
                        const Divider(height: 1, color: Hue.hair),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                          child: _Ideas(
                            ideas: ideas,
                            onAdd: busy ? null : onIdea,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Things this trip may need that are not on the list: one tap each.
class _Ideas extends StatelessWidget {
  const _Ideas({required this.ideas, required this.onAdd});
  final List<PackingIdea> ideas;
  final ValueChanged<PackingIdea>? onAdd;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final idea in ideas)
        ActionChip(
          avatar: const Icon(Icons.add_rounded, size: 18, color: Hue.link),
          label: Text(idea.title, style: Hue.body(13)),
          tooltip: 'Add ${idea.title}',
          backgroundColor: Hue.white,
          side: const BorderSide(color: Hue.line),
          shape: const StadiumBorder(),
          onPressed: onAdd == null ? null : () => onAdd!(idea),
        ),
    ],
  );
}

/// An empty list: ours for this trip, or the one from the last trip.
class _Start extends StatelessWidget {
  const _Start({
    required this.list,
    required this.busy,
    required this.onIdeas,
    required this.onCopy,
  });
  final PackingList list;
  final bool busy;
  final VoidCallback onIdeas;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.mint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Start with a list made for this trip',
          style: Hue.display(20, color: Hue.green),
        ),
        const SizedBox(height: 4),
        Text(
          '${list.ideas.length} things for the place, the days and who is coming. Swipe away what you do not need, or type your own below.',
          style: Hue.body(14, color: Hue.green, height: 1.45),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final group in _ordered(list.groups))
              if (list.ideas.where((i) => i.group == group).length case final n
                  when n > 0)
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
                  decoration: BoxDecoration(
                    color: Hue.white,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_icons[group], size: 17, color: Hue.green),
                      const SizedBox(width: 6),
                      Text('${_name(group)} $n', style: Hue.body(13)),
                    ],
                  ),
                ),
          ],
        ),
        const SizedBox(height: 16),
        HueButton('Use this list', busy: busy, onPressed: onIdeas),
        for (final other in list.others) ...[
          const SizedBox(height: 8),
          HueButton(
            'Copy from ${other.title} (${other.count})',
            secondary: true,
            onPressed: busy ? null : () => onCopy(other.planId),
          ),
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.item,
    required this.onTick,
    required this.onRemove,
    required this.onEdit,
  });
  final PackingItem item;
  final VoidCallback onTick;
  final VoidCallback onRemove;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Dismissible(
    key: ValueKey('swipe ${item.id}'),
    direction: DismissDirection.endToStart,
    background: Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 18),
      color: Hue.blush,
      child: Text(
        'Remove',
        style: Hue.body(14, weight: FontWeight.w700, color: Hue.warn),
      ),
    ),
    // The list redraws from what was saved, so the row never leaves by itself.
    confirmDismiss: (_) async {
      onRemove();
      return false;
    },
    child: _content(context),
  );

  Widget _content(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          checked: item.packed,
          child: InkWell(
            onTap: onTick,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 11, 4, 11),
              child: Row(
                children: [
                  HueTick(
                    done: item.packed,
                    size: 26,
                    color: Hue.green,
                    offColor: Hue.faint,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration: HueMotion.of(context),
                      style:
                          Hue.body(
                            15,
                            color: item.packed ? Hue.muted : Hue.ink,
                          ).copyWith(
                            decoration: item.packed
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                      child: Text(item.title),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Change ${item.title}',
        onPressed: onEdit,
        icon: const Icon(Icons.more_horiz_rounded, color: Hue.muted),
      ),
    ],
  );
}

typedef _Change = ({String title, String group, bool remove});

class _EditItem extends StatefulWidget {
  const _EditItem({required this.item, required this.groups});
  final PackingItem item;
  final List<String> groups;

  @override
  State<_EditItem> createState() => _EditItemState();
}

class _EditItemState extends State<_EditItem> {
  late final _title = TextEditingController(text: widget.item.title);
  late String _group = widget.item.group;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _close({bool remove = false}) {
    final title = _title.text.trim();
    if (title.isEmpty && !remove) return;
    Navigator.of(context).pop((title: title, group: _group, remove: remove));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _title,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _close(),
        style: Hue.body(15),
        decoration: hueField('What is it?'),
      ),
      const SizedBox(height: 6),
      HueChipWrap(
        options: [for (final g in _ordered(widget.groups)) _name(g)],
        isSelected: (name) => name == _name(_group),
        onTap: (name) => setState(
          () => _group = widget.groups.firstWhere((g) => _name(g) == name),
        ),
      ),
      const SizedBox(height: 18),
      HueButton('Save', onPressed: _close),
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: () => _close(remove: true),
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
        style: TextButton.styleFrom(foregroundColor: Hue.link),
        label: Text(
          'Remove from the list',
          style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
        ),
      ),
    ],
  );
}
