import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'studio_api.dart';

const _sectionNames = {
  'feat': 'Featured trip',
  'group': 'Group trips',
  'trips': 'All trips',
  'gear': 'Gear I use',
  'help': 'Calls and DMs',
  'reels': 'Reels',
};

// ───────────────────────────── Create ─────────────────────────────

class StudioCreateScreen extends StatelessWidget {
  const StudioCreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final rows = [
      (
        mark: 'TRIP',
        title: 'Build a trip',
        sub: 'Stops, stays, days. Sell it or give it away.',
        go: '/creator/build',
        bg: Hue.green,
        fg: Colors.white,
      ),
      (
        mark: 'GROUP',
        title: 'Host a group trip',
        sub: 'Run a live trip on fixed dates with seats.',
        go: '/creator/group',
        bg: Hue.blush,
        fg: Hue.rust,
      ),
      (
        mark: 'STORY',
        title: 'Write a story',
        sub: 'A place guide with finds, plans and blogs.',
        go: '/studio/new',
        bg: Hue.mint,
        fg: Hue.green,
      ),
      (
        mark: 'SHORT',
        title: 'Post a short video',
        sub: 'A reel travellers can save to their plans.',
        go: '/studio/short',
        bg: Hue.ink,
        fg: Hue.peach,
      ),
      (
        mark: 'DESK',
        title: 'Your stories',
        sub: 'Edit stories you have started.',
        go: '/studio',
        bg: Hue.hair,
        fg: Hue.ink,
      ),
    ];
    return HuePage(
      title: 'Create',
      sub: 'What do you want to make?',
      children: [
        for (final r in rows)
          HueCard(
            onTap: () => context.push(r.go),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: r.bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    r.mark,
                    style: Hue.body(10, weight: FontWeight.w800, color: r.fg),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      Text(r.sub, style: Hue.body(12, color: Hue.muted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Hue.muted),
              ],
            ),
          ),
      ],
    );
  }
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

class _StudioShopScreenState extends ConsumerState<StudioShopScreen> {
  late String tab = widget.tab == 'Marketplace' ? 'Marketplace' : 'Storefront';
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
      setState(
        () => tab = widget.tab == 'Marketplace' ? 'Marketplace' : 'Storefront',
      );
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

  void _move(int i, int by) => setState(() {
    final list = sections!;
    final item = list.removeAt(i);
    list.insert(i + by, item);
    dirty = true;
  });

  @override
  Widget build(BuildContext context) {
    return HuePage(
      title: 'Shop',
      sub: tab == 'Storefront'
          ? 'How your page looks to travellers'
          : 'Products you link and brand offers',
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
      footer: tab == 'Storefront'
          ? (dirty
                ? HueButton('Save storefront', busy: saving, onPressed: _save)
                : null)
          : HueButton(
              'Add a product',
              icon: Icons.add_rounded,
              onPressed: _addProduct,
            ),
      children: [
        HueSegment(
          options: const ['Storefront', 'Marketplace'],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        if (tab == 'Storefront') ..._storefront(),
        if (tab == 'Marketplace') ..._market(),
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
              Text('SECTION ORDER', style: Hue.label()),
              const SizedBox(height: 8),
              HueCard(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < list.length; i++)
                      Container(
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : const Border(top: BorderSide(color: Hue.hair)),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 6),
                            Text(
                              '${i + 1}',
                              style: Hue.body(
                                13,
                                weight: FontWeight.w700,
                                color: Hue.muted,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _sectionNames[list[i]] ?? list[i],
                                style: Hue.body(
                                  14,
                                  weight: FontWeight.w600,
                                  color: hidden.contains(list[i])
                                      ? Hue.faint
                                      : Hue.ink,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Move up',
                              onPressed: i == 0 ? null : () => _move(i, -1),
                              icon: const Icon(
                                Icons.arrow_upward_rounded,
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Move down',
                              onPressed: i == list.length - 1
                                  ? null
                                  : () => _move(i, 1),
                              icon: const Icon(
                                Icons.arrow_downward_rounded,
                                size: 18,
                              ),
                            ),
                            Switch.adaptive(
                              value: !hidden.contains(list[i]),
                              activeTrackColor: Hue.green,
                              onChanged: (v) => setState(() {
                                v
                                    ? hidden.remove(list[i])
                                    : hidden.add(list[i]);
                                dirty = true;
                              }),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text('FEATURED TRIP', style: Hue.label()),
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
              const SizedBox(height: 18),
              Text('REELS THAT OPEN A TRIP', style: Hue.label()),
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
                borderSide: const BorderSide(color: Hue.line),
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
    final list = products.asData?.value ?? const <Json>[];
    return [
      Row(
        children: [
          for (final x in [
            (l: 'Listed', v: list.where((p) => p.b('listed')).length),
            (l: 'Clicks', v: list.fold<int>(0, (a, p) => a + p.i('clicks'))),
            (l: 'Sold', v: list.fold<int>(0, (a, p) => a + p.i('sales'))),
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
            if (x.l != 'Sold') const SizedBox(width: 10),
          ],
        ],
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
      const HueSectionHeader('Your products'),
      products.when(
        loading: () => const HueLoading(height: 120),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(studioProductsProvider),
        ),
        data: (list) => list.isEmpty
            ? HueCard(
                child: Text(
                  'Link gear, toiletries, snacks or an eSIM you use. You earn when travellers buy.',
                  style: Hue.body(13, color: Hue.muted),
                ),
              )
            : Column(
                children: [
                  for (final p in list) ...[
                    HueCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const KindMark('Buy', size: 40),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.s('title'),
                                      style: Hue.body(
                                        14,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${p.s('category')} · ${p.s('partner')}${p.d('commissionPct') > 0 ? ' · ${p.d('commissionPct').toStringAsFixed(0)}%' : ''}',
                                      style: Hue.body(12, color: Hue.muted),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove ${p.s('title')}',
                                onPressed: () => _product(p, null),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                  color: Hue.muted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              HueChip(
                                p.b('listed') ? 'Listed' : 'Hidden',
                                selected: p.b('listed'),
                                onTap: () =>
                                    _product(p, {'listed': !p.b('listed')}),
                              ),
                              if (p.b('boosted'))
                                HueBadge(
                                  'Boosted to ${p.s('boostedUntil').split('T').first}',
                                  bg: Hue.blush,
                                  fg: Hue.rust,
                                )
                              else
                                HueChip(
                                  'Boost ₹999 for 7 days',
                                  selected: false,
                                  onTap: () => _boost(p),
                                ),
                            ],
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

  Future<void> _product(Json p, Json? patch) async {
    try {
      final api = ref.read(studioApiProvider);
      patch == null
          ? await api.removeProduct(p.s('id'))
          : await api.patchProduct(p.s('id'), patch);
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

  Future<void> _addProduct() async {
    final link = TextEditingController();
    final name = TextEditingController();
    var category = 'Gear';
    final chosen = <String>{};
    final trips =
        (ref.read(studioTripsProvider).asData?.value ?? const <Json>[])
            .where((t) => t.s('status') != 'archived')
            .toList();
    await showHueSheet<void>(
      context,
      title: 'Add a product',
      sub: 'Paste a product or affiliate link',
      builder: (sheetContext, setSheet) {
        InputDecoration deco(String hint) => InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: Hue.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Hue.line),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: link,
              keyboardType: TextInputType.url,
              onChanged: (_) => setSheet(() {}),
              style: Hue.body(14),
              decoration: deco('https://'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: name,
              style: Hue.body(14),
              decoration: deco('Name (optional)'),
            ),
            const SizedBox(height: 14),
            Text('CATEGORY', style: Hue.label()),
            const SizedBox(height: 8),
            HueChipWrap(
              options: const [
                'Gear',
                'Toiletries',
                'Snacks',
                'SIM and data',
                'Clothing',
              ],
              isSelected: (v) => v == category,
              onTap: (v) => setSheet(() => category = v),
            ),
            if (trips.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('SHOW ON TRIPS', style: Hue.label()),
              const SizedBox(height: 8),
              HueChipWrap(
                options: [for (final t in trips) t.s('title')],
                isSelected: (v) => trips.any(
                  (t) => t.s('title') == v && chosen.contains(t.s('id')),
                ),
                onTap: (v) => setSheet(() {
                  final id = trips.firstWhere((t) => t.s('title') == v).s('id');
                  chosen.contains(id) ? chosen.remove(id) : chosen.add(id);
                }),
              ),
            ],
            const SizedBox(height: 16),
            HueButton(
              'Add product',
              onPressed: Uri.tryParse(link.text.trim())?.hasScheme != true
                  ? null
                  : () async {
                      try {
                        await ref.read(studioApiProvider).addProduct({
                          'url': link.text.trim(),
                          if (name.text.trim().isNotEmpty)
                            'title': name.text.trim(),
                          'category': category,
                          'templateIds': chosen.toList(),
                        });
                        ref.invalidate(studioProductsProvider);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      } catch (e) {
                        if (sheetContext.mounted) {
                          hueToast(sheetContext, hueError(e));
                        }
                      }
                    },
            ),
          ],
        );
      },
    );
    link.dispose();
    name.dispose();
  }
}
