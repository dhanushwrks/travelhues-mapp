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
          (title: w, group: known[w.toLowerCase()] ?? 'Other'),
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
    final list = ref.watch(packingProvider(widget.planId));
    return HuePage(
      title: 'Packing list',
      sub: 'Your own list. Nobody else on the trip sees it.',
      back: true,
      onBack: () => context.canPop()
          ? context.pop()
          : context.go('/trips/plan/${widget.planId}'),
      onRefresh: () async => ref.invalidate(packingProvider(widget.planId)),
      children: list.when(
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

  List<Widget> _body(PackingList list) {
    final items = list.items;
    final all = items.isNotEmpty && list.packed == items.length;
    return [
      if (items.isEmpty)
        _Start(
          list: list,
          busy: _busy,
          onIdeas: () => _run(() => _list.add(list.ideas)),
          onCopy: (id) => _run(() => _list.copy(id)),
        )
      else
        HueCard(
          color: all ? Hue.mint : Hue.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                all
                    ? 'All packed. Have a good trip!'
                    : '${list.packed} of ${items.length} packed',
                style: Hue.display(20, color: all ? Hue.green : Hue.ink),
              ),
              const SizedBox(height: 10),
              HueProgress(list.packed / items.length, fill: Hue.green),
              if (all) ...[
                const SizedBox(height: 12),
                HueButton(
                  'Untick all for the way home',
                  secondary: true,
                  onPressed: _busy ? null : () => _run(_list.unpack),
                ),
              ],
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
      for (final group in _ordered(list.groups))
        if ([for (final i in items) if (i.group == group) i] case final own
            when own.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(_icons[group], size: 20, color: Hue.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _name(group),
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${own.where((i) => i.packed).length} of ${own.length}',
                    style: Hue.body(13, color: Hue.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              HueCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Column(
                  children: [
                    for (final (i, item) in own.indexed) ...[
                      if (i > 0) const Divider(height: 1, color: Hue.hair),
                      _Row(
                        key: ValueKey(item.id),
                        item: item,
                        onTick: () => _tick(item),
                        onEdit: () => _edit(item, list.groups),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
      if (items.isNotEmpty && list.ideas.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HueSectionHeader('Forgot something?'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final idea in list.ideas)
                  ActionChip(
                    avatar: const Icon(
                      Icons.add_rounded,
                      size: 18,
                      color: Hue.link,
                    ),
                    label: Text(idea.title, style: Hue.body(13)),
                    tooltip: 'Add ${idea.title}',
                    backgroundColor: Hue.white,
                    side: const BorderSide(color: Hue.line),
                    shape: const StadiumBorder(),
                    onPressed: _busy ? null : () => _run(() => _list.add([idea])),
                  ),
              ],
            ),
          ],
        ),
    ];
  }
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
          '${list.ideas.length} things for the place, the days and who is coming. Keep what you need, remove the rest, add your own.',
          style: Hue.body(14, color: Hue.green, height: 1.45),
        ),
        const SizedBox(height: 14),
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
    required this.onEdit,
  });
  final PackingItem item;
  final VoidCallback onTick;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          checked: item.packed,
          child: InkWell(
            onTap: onTick,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 4, 12),
              child: Row(
                children: [
                  Icon(
                    item.packed
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    size: 26,
                    color: item.packed ? Hue.green : Hue.faint,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.title,
                      style: Hue.body(
                        15,
                        color: item.packed ? Hue.muted : Hue.ink,
                      ).copyWith(
                        decoration: item.packed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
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
