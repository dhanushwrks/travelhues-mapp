import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import 'book_with.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';

/// "₹2,100", or "USD 25" for a currency we do not write a sign for.
String dealMoney(double amount, String currency) =>
    currency == 'INR' ? formatInr(amount) : '$currency ${amount.round()}';

/// Tours with the partner's own prices. Shows nothing when there are none: a
/// price is never guessed.
class DealRail extends ConsumerWidget {
  const DealRail({
    super.key,
    required this.ask,
    required this.surface,
    this.tripId = '',
    this.addLabel = '',
    this.onAdd,
  });
  final NearbyAsk ask;
  final String surface;
  final String tripId;
  final String addLabel;
  final Future<void> Function(NearbyPlace)? onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // While it loads and when it fails there is simply no rail: it is an extra.
    final deals = ref.watch(dealsProvider(ask)).value;
    if (deals == null || deals.items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HueSectionHeader('Tours and prices in ${ask.place}'),
          const SizedBox(height: 10),
          HueRail(
            height: 128 + 26 + MediaQuery.textScalerOf(context).scale(122),
            children: [
              for (final deal in deals.items)
                _DealCard(
                  deal: deal,
                  wish: _wish(deal),
                  art: StockArt.forPlace('${ask.place} ${ask.destination}'),
                  onTap: () => _open(context, deal),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              [
                'Prices from ${deals.partner}, for one person.',
                if (deals.items.any((d) => d.link.affiliate)) partnerDisclosure,
              ].join(' '),
              style: Hue.body(12, color: Hue.muted, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Wish _wish(Deal deal) => Wish(
    name: deal.title,
    category: 'activity',
    town: ask.place,
    country: ask.destination,
  );

  void _open(BuildContext context, Deal deal) => showHueSheet<void>(
    context,
    title: deal.title,
    sub: ask.place,
    mark: SaveHeart(_wish(deal)),
    builder: (sheetContext, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (deal.photo.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(height: 190, child: StockArt(deal.photo)),
          ),
          const SizedBox(height: 14),
        ],
        if (deal.facts.isNotEmpty) ...[
          _DealFacts(deal: deal, size: 15),
          const SizedBox(height: 8),
        ],
        _DealPrice(deal: deal, size: 22),
        const SizedBox(height: 16),
        BookWith(
          links: [deal.link],
          title: 'See dates and book on',
          surface: '$surface-deal',
          tripId: tripId,
        ),
        if (onAdd != null) ...[
          const SizedBox(height: 16),
          HueButton(
            addLabel,
            icon: Icons.add_rounded,
            onPressed: () async {
              Navigator.of(sheetContext).pop();
              await onAdd!(NearbyPlace(name: deal.title, bookAt: const []));
            },
          ),
        ],
      ],
    ),
  );
}

class _DealCard extends StatelessWidget {
  const _DealCard({
    required this.deal,
    required this.wish,
    required this.art,
    required this.onTap,
  });
  final Deal deal;
  final Wish wish;

  /// Shown when the tour has no photo.
  final String art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 232,
    child: HueCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 128,
            child: Stack(
              fit: StackFit.expand,
              children: [
                StockArt(deal.photo.isEmpty ? art : deal.photo),
                Positioned(
                  right: 2,
                  top: 2,
                  child: SaveHeart(wish, onPhoto: true),
                ),
                if (deal.percentOff > 0)
                  Positioned(
                    left: 10,
                    top: 10,
                    child: HueBadge(
                      '${deal.percentOff}% off',
                      bg: Hue.brand,
                      fg: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      deal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(15, weight: FontWeight.w600, height: 1.3),
                    ),
                  ),
                  if (deal.facts.isNotEmpty) _DealFacts(deal: deal, size: 13),
                  const SizedBox(height: 4),
                  _DealPrice(deal: deal, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _DealFacts extends StatelessWidget {
  const _DealFacts({required this.deal, required this.size});
  final Deal deal;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (deal.rating != null) ...[
        Icon(Icons.star_rounded, size: size + 3, color: Hue.brand),
        const SizedBox(width: 3),
      ],
      Expanded(
        child: Text(
          deal.facts,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Hue.body(size, color: Hue.muted),
        ),
      ),
    ],
  );
}

class _DealPrice extends StatelessWidget {
  const _DealPrice({required this.deal, required this.size});
  final Deal deal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final price = dealMoney(deal.price, deal.currency);
    final before = dealMoney(deal.priceBefore, deal.currency);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'From $price',
            style: Hue.body(size, weight: FontWeight.w700),
          ),
          if (deal.percentOff > 0) ...[
            const TextSpan(text: '  '),
            TextSpan(
              text: before,
              style: Hue.body(
                size * 0.8,
                color: Hue.muted,
              ).copyWith(decoration: TextDecoration.lineThrough),
            ),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      semanticsLabel: deal.percentOff > 0
          ? 'From $price for one person, was $before'
          : 'From $price for one person',
    );
  }
}

/// The partner's own card for one tour, with today's price and dates. It takes
/// no room until it has loaded, so without a connection nothing looks broken.
class PriceCard extends ConsumerStatefulWidget {
  const PriceCard({
    super.key,
    required this.link,
    required this.surface,
    this.tripId = '',
    this.itemId = '',
  });
  final BookingLink link;
  final String surface;
  final String tripId;
  final String itemId;

  @override
  ConsumerState<PriceCard> createState() => _PriceCardState();
}

class _PriceCardState extends ConsumerState<PriceCard> {
  WebViewController? _web;
  double _height = 0;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    // Not on every platform, and not in tests.
    if (WebViewPlatform.instance == null) return;
    final page = Uri.parse(mediaUrl(widget.link.card));
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // The partner's card has its own white page, also in the dark.
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel('PriceCard', onMessageReceived: _sized)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final to = Uri.tryParse(request.url);
            if (to == page || !request.isMainFrame) {
              return NavigationDecision.navigate;
            }
            // Their page opens like every partner page: counted, in a real browser.
            if (to != null && isPartnerPage(to)) _open(to);
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(page);
  }

  void _sized(JavaScriptMessage message) {
    final height = double.tryParse(message.message) ?? 0;
    if (mounted && height > 60) {
      setState(() => _height = height.clamp(0, 760));
    }
  }

  Future<void> _open(Uri to) async {
    if (_opening) return;
    _opening = true;
    await openPartner(
      context,
      ref,
      widget.link,
      surface: '${widget.surface}-price',
      tripId: widget.tripId,
      itemId: widget.itemId,
      page: to,
    );
    _opening = false;
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    if (web == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_height > 0) ...[
          Text(
            "TODAY'S PRICE ON ${widget.link.partner.toUpperCase()}",
            style: Hue.label(),
          ),
          const SizedBox(height: 8),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          // One pixel until then, or it would never be drawn and never load.
          child: SizedBox(
            height: _height == 0 ? 1 : _height,
            child: WebViewWidget(controller: web),
          ),
        ),
        if (_height > 0) const SizedBox(height: 18),
      ],
    );
  }
}

/// GetYourGuide's own site, and nothing that only looks like it.
bool isPartnerPage(Uri to) =>
    to.isScheme('https') &&
    (to.host == 'getyourguide.com' || to.host.endsWith('.getyourguide.com'));

/// Their page with our click number on it, so a booking can be matched.
Uri withClick(Uri page, Uri counted) {
  final click = counted.queryParameters['cmp'] ?? '';
  return click.isEmpty
      ? page
      : page.replace(queryParameters: {...page.queryParameters, 'cmp': click});
}
