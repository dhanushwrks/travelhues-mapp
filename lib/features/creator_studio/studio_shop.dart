import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import '../creators/promo_shelf.dart';
import 'promo_group_card.dart';
import 'studio_api.dart';

const _sectionNames = {
  'feat': 'Featured trip',
  'group': 'Group trips',
  'trips': 'All trips',
  'gear': 'Promo items',
  'help': 'Services',
  'reels': 'Reels',
};
const _sectionIcons = {
  'feat': Icons.star_outline_rounded,
  'group': Icons.groups_2_outlined,
  'trips': Icons.route_rounded,
  'gear': Icons.shopping_bag_outlined,
  'help': Icons.forum_outlined,
  'reels': Icons.smart_display_outlined,
};

/// One part of the public page: hold the handle to move it, or switch it off.
class _SectionRow extends StatelessWidget {
  const _SectionRow({
    super.key,
    required this.index,
    required this.icon,
    required this.name,
    required this.shown,
    required this.onShown,
  });
  final int index;
  final IconData icon;
  final String name;
  final bool shown;
  final ValueChanged<bool> onShown;

  @override
  Widget build(BuildContext context) => Material(
    color: Hue.white,
    child: Row(
      children: [
        ReorderableDragStartListener(
          index: index,
          child: Tooltip(
            message: 'Move $name',
            child: SizedBox(
              width: 48,
              height: 52,
              child: Icon(Icons.drag_indicator_rounded, color: Hue.faint),
            ),
          ),
        ),
        Icon(icon, size: 22, color: shown ? Hue.link : Hue.faint),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            name,
            style: Hue.body(
              15,
              weight: FontWeight.w600,
              color: shown ? Hue.ink : Hue.faint,
            ),
          ),
        ),
        Semantics(
          label: 'Show $name',
          child: Switch.adaptive(
            value: shown,
            activeTrackColor: Hue.brand,
            onChanged: onShown,
          ),
        ),
        const SizedBox(width: 10),
      ],
    ),
  );
}

// ───────────────────────────── Create ─────────────────────────────

class StudioCreateScreen extends StatelessWidget {
  const StudioCreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(String go) => context.push(go);
    return HuePage(
      title: 'Create',
      sub: 'What do you want to make?',
      gap: 22,
      children: [
        // The two things people pay for.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MakeTile(
                  icon: Icons.route_rounded,
                  title: 'Build a trip',
                  sub: 'Sell it or give it away',
                  color: Hue.brick,
                  onTap: () => open('/creator/build'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MakeTile(
                  icon: Icons.groups_2_rounded,
                  title: 'Host a group trip',
                  sub: 'Fixed dates, with seats',
                  color: Hue.leaf,
                  onTap: () => open('/creator/group'),
                ),
              ),
            ],
          ),
        ),
        HueGroup(
          title: 'Get seen',
          children: [
            HueRow(
              icon: Icons.smart_display_outlined,
              title: 'Show a trip in a video',
              sub: 'Plays on Home and Discover. A tap opens your trip.',
              onTap: () => open('/creator/videos'),
            ),
            HueRow(
              icon: Icons.play_circle_outline_rounded,
              title: 'Post a short video',
              sub: 'Travellers can save it to their plans.',
              onTap: () => open('/studio/short'),
            ),
          ],
        ),
        HueGroup(
          title: 'Share what you know',
          children: [
            HueRow(
              icon: Icons.edit_note_rounded,
              title: 'Write a story',
              sub: 'A place guide with finds, plans and blogs.',
              onTap: () => open('/studio/new'),
            ),
            HueRow(
              icon: Icons.auto_stories_outlined,
              title: 'Your stories',
              sub: 'Go on with one you have started.',
              onTap: () => open('/studio'),
            ),
          ],
        ),
        HueGroup(
          title: 'Things you use',
          children: [
            HueRow(
              icon: Icons.shopping_bag_outlined,
              title: 'Add promo items',
              sub: 'A group of products with your own links.',
              onTap: () => open('/creator/promo'),
            ),
          ],
        ),
      ],
    );
  }
}

class _MakeTile extends StatelessWidget {
  const _MakeTile({
    required this.icon,
    required this.title,
    required this.sub,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String sub;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    color: color,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 30, color: Colors.white),
          const SizedBox(height: 18),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.display(19, color: Colors.white)),
              const SizedBox(height: 4),
              Text(
                sub,
                style: Hue.body(13, color: Colors.white, height: 1.35),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Shop ─────────────────────────────

class StudioShopScreen extends ConsumerStatefulWidget {
  const StudioShopScreen({
    super.key,
    this.tab = 'Storefront',
    this.add = false,
  });
  final String tab;
  final bool add;

  @override
  ConsumerState<StudioShopScreen> createState() => _StudioShopScreenState();
}

/// Older links and the API still say Marketplace.
String _tabOf(String tab) =>
    tab == 'Marketplace' || tab == 'Promo items' ? 'Promo items' : 'Storefront';

class _StudioShopScreenState extends ConsumerState<StudioShopScreen> {
  late String tab = _tabOf(widget.tab);
  List<String>? sections;
  Set<String> hidden = {};
  String? featured;
  Map<String, String> reelLinks = {};
  bool dirty = false;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.add) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _addProduct());
    }
  }

  @override
  void didUpdateWidget(covariant StudioShopScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) {
      setState(() => tab = _tabOf(widget.tab));
    }
    if (widget.add && !old.add) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _addProduct());
    }
  }

  void _load(Json layout) {
    if (sections != null) return;
    sections = layout.strs('sections');
    hidden = layout.strs('hidden').toSet();
    featured = layout['featuredTemplateId'] as String?;
    reelLinks = layout.m('reelLinks').map((k, v) => MapEntry(k, '$v'));
  }

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      await ref.read(studioApiProvider).saveLayout({
        'sections': sections,
        'hidden': hidden.toList(),
        'featuredTemplateId': featured,
        'reelLinks': reelLinks,
      });
      ref.invalidate(studioLayoutProvider);
      if (mounted) {
        setState(() => dirty = false);
        hueToast(context, 'Storefront saved');
      }
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _move(int from, int to) => setState(() {
    final list = sections!;
    list.insert(to, list.removeAt(from));
    dirty = true;
  });

  @override
  Widget build(BuildContext context) {
    return HuePage(
      title: 'Shop',
      sub: tab == 'Storefront'
          ? 'How your page looks to travellers'
          : 'Things you use, with your own affiliate links',
      onRefresh: () async {
        ref.invalidate(studioLayoutProvider);
        ref.invalidate(studioProductsProvider);
        ref.invalidate(studioOffersProvider);
      },
      actions: [
        if (tab == 'Storefront')
          HueRoundButton(
            icon: Icons.visibility_outlined,
            label: 'See your page',
            onTap: () => context.push('/storefront/profile'),
          ),
      ],
      tab: tab,
      footer: tab == 'Storefront'
          ? (dirty
                ? HueButton('Save storefront', busy: saving, onPressed: _save)
                : null)
          : HueButton(
              'Add a group',
              icon: Icons.add_rounded,
              onPressed: _addProduct,
            ),
      children: [
        HueSegment(
          options: const ['Storefront', 'Promo items'],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        if (tab == 'Storefront') ..._storefront(),
        if (tab == 'Promo items') ..._market(),
      ],
    );
  }

  List<Widget> _storefront() {
    final layout = ref.watch(studioLayoutProvider);
    final trips =
        ref.watch(studioTripsProvider).asData?.value ?? const <Json>[];
    final live = trips.where((t) => t.s('status') == 'live').toList();
    return [
      layout.when(
        loading: () => const HueLoading(height: 300),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(studioLayoutProvider),
        ),
        data: (l) {
          _load(l);
          final list = sections!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HueSectionHeader('What is on it'),
              Text(
                'Hold and drag to change the order.',
                style: Hue.body(13, color: Hue.muted),
              ),
              const SizedBox(height: 10),
              HueCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorderItem: _move,
                  children: [
                    for (final (i, key) in list.indexed)
                      _SectionRow(
                        key: ValueKey(key),
                        index: i,
                        icon: _sectionIcons[key] ?? Icons.widgets_outlined,
                        name: _sectionNames[key] ?? key,
                        shown: !hidden.contains(key),
                        onShown: (v) => setState(() {
                          v ? hidden.remove(key) : hidden.add(key);
                          dirty = true;
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              const HueSectionHeader('Featured trip'),
              const SizedBox(height: 8),
              if (live.isEmpty)
                Text(
                  'Publish a trip to feature it.',
                  style: Hue.body(13, color: Hue.muted),
                )
              else
                HueChipWrap(
                  options: [for (final t in live) t.s('title')],
                  isSelected: (v) => live.any(
                    (t) => t.s('title') == v && t.s('id') == featured,
                  ),
                  onTap: (v) => setState(() {
                    featured = live
                        .firstWhere((t) => t.s('title') == v)
                        .s('id');
                    dirty = true;
                  }),
                ),
              const SizedBox(height: 26),
              const HueSectionHeader('Reels that open a trip'),
              const SizedBox(height: 8),
              HueCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (reelLinks.isEmpty)
                      Text(
                        'Attach a reel so tapping it on your page opens the trip.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                    for (final e in reelLinks.entries)
                      Row(
                        children: [
                          const KindMark('Reel', size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${e.key} → ${trips.where((t) => t.s('id') == e.value).firstOrNull?.s('title') ?? 'trip'}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(13),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Detach reel',
                            onPressed: () => setState(() {
                              reelLinks.remove(e.key);
                              dirty = true;
                            }),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                    if (live.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      HueButton(
                        'Attach a reel',
                        secondary: true,
                        onPressed: () => _attachReel(live),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ];
  }

  Future<void> _attachReel(List<Json> live) async {
    final link = TextEditingController();
    var trip = live.first.s('id');
    final reels = {for (final t in live) ...t.strs('reels')}.toList();
    await showHueSheet<void>(
      context,
      title: 'Attach a reel',
      sub: 'Tapping the reel on your page opens the trip',
      builder: (sheetContext, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (reels.isNotEmpty) ...[
            Text('FROM YOUR TRIPS', style: Hue.label()),
            const SizedBox(height: 8),
            HueChipWrap(
              options: reels,
              isSelected: (v) => link.text == v,
              onTap: (v) => setSheet(() => link.text = v),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: link,
            onChanged: (_) => setSheet(() {}),
            keyboardType: TextInputType.url,
            style: Hue.body(14),
            decoration: InputDecoration(
              hintText: 'Reel link',
              filled: true,
              fillColor: Hue.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: Hue.line),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('OPENS', style: Hue.label()),
          const SizedBox(height: 8),
          HueChipWrap(
            options: [for (final t in live) t.s('title')],
            isSelected: (v) =>
                live.any((t) => t.s('title') == v && t.s('id') == trip),
            onTap: (v) => setSheet(
              () => trip = live.firstWhere((t) => t.s('title') == v).s('id'),
            ),
          ),
          const SizedBox(height: 14),
          HueButton(
            'Attach',
            onPressed: link.text.trim().isEmpty
                ? null
                : () {
                    setState(() {
                      reelLinks[link.text.trim()] = trip;
                      dirty = true;
                    });
                    Navigator.of(sheetContext).pop();
                  },
          ),
        ],
      ),
    );
    link.dispose();
  }

  List<Widget> _market() {
    final products = ref.watch(studioProductsProvider);
    final offers = ref.watch(studioOffersProvider);
    final paymentsOpen =
        ref.watch(studioSetupProvider).asData?.value.b('paymentsOpen') ?? false;
    final list = products.asData?.value ?? const <Json>[];
    return [
      Row(
        children: [
          for (final x in [
            (l: 'Listed', v: list.where((p) => p.b('listed')).length),
            (l: 'Clicks', v: list.fold<int>(0, (a, p) => a + p.i('clicks'))),
            (l: 'Hidden', v: list.where((p) => !p.b('listed')).length),
          ]) ...[
            Expanded(
              child: HueCard(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    Text('${x.v}', style: Hue.display(22)),
                    Text(x.l, style: Hue.body(12, color: Hue.muted)),
                  ],
                ),
              ),
            ),
            if (x.l != 'Hidden') const SizedBox(width: 10),
          ],
        ],
      ),
      const HueSectionHeader('Your promo items'),
      products.when(
        loading: () => const HueLoading(height: 120),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(studioProductsProvider),
        ),
        data: (list) => list.isEmpty
            ? HueCard(
                child: Text(
                  'Make a group such as “My beach bag” and add the products you use, with your affiliate links and photos. The shop pays you when someone buys.',
                  style: Hue.body(13, color: Hue.muted),
                ),
              )
            : Column(
                children: [
                  for (final (name, items) in promoGroups(list))
                    for (final part
                        in name.isEmpty ? [for (final p in items) [p]] : [items])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: PromoGroupCard(
                          name: name,
                          items: part,
                          onHide: (p) => _product(p, {'listed': !p.b('listed')}),
                          onBoost: paymentsOpen ? _boost : null,
                        ),
                      ),
                ],
              ),
      ),
      HueSectionHeader(
        'Brand offers',
        note: offers.asData?.value.any((o) => o.b('sample')) == true
            ? 'Sample offers'
            : null,
      ),
      offers.when(
        loading: () => const HueLoading(height: 120),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(studioOffersProvider),
        ),
        data: (list) => Column(
          children: [
            for (final o in list) ...[
              HueCard(
                color: o.s('status') == 'pending' ? Hue.white : Hue.hair,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      o.s('brand').toUpperCase(),
                      style: Hue.label(color: Hue.clay),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      o.s('title'),
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    Text(o.s('terms'), style: Hue.body(12, color: Hue.muted)),
                    const SizedBox(height: 10),
                    if (o.s('status') == 'pending')
                      Row(
                        children: [
                          Expanded(
                            child: HueButton(
                              'Decline',
                              secondary: true,
                              onPressed: () => _decide(o, false),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: HueButton(
                              'Accept',
                              onPressed: () => _decide(o, true),
                            ),
                          ),
                        ],
                      )
                    else
                      HueBadge(
                        o.s('status') == 'accepted' ? 'Accepted' : 'Declined',
                        bg: o.s('status') == 'accepted' ? Hue.mint : Hue.line,
                        fg: Hue.green,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    ];
  }

  Future<void> _decide(Json o, bool accept) async {
    try {
      await ref.read(studioApiProvider).decideOffer(o.s('id'), accept);
      ref.invalidate(studioOffersProvider);
      ref.invalidate(studioSummaryProvider);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _product(Json p, Json patch) async {
    try {
      await ref.read(studioApiProvider).patchProduct(p.s('id'), patch);
      ref.invalidate(studioProductsProvider);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _boost(Json p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Boost this product?'),
        content: const Text(
          'It shows first on your page and your trips for 7 days. This build marks it boosted without charging you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Boost'),
          ),
        ],
      ),
    );
    if (ok == true) await _product(p, {'boost': true});
  }

  Future<void> _addProduct() async => context.push('/creator/promo');
}
