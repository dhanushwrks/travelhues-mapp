import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import '../onboarding/onboarding_kit.dart' show openLegal;
import 'deal_cards.dart';
import 'place_about.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

const partnerDisclosure =
    'Travelhues may earn a commission when you book through partner links, at no extra cost to you.';

/// Opens a partner's page inside the app's own browser tab, where saved logins
/// and cards work. Every way out to a partner goes through here.
Future<bool> openPartner(
  BuildContext context,
  WidgetRef ref,
  BookingLink link, {
  required String surface,
  String tripId = '',
  String itemId = '',

  /// The page of theirs that was tapped, when it is not a search of ours.
  Uri? page,
}) async {
  try {
    final counted = Uri.parse(
      await ref
          .read(plannerRepositoryProvider)
          .partnerUrl(link, surface: surface, tripId: tripId, itemId: itemId),
    );
    final url = page == null ? counted : withClick(page, counted);
    if (!url.isScheme('https')) throw const FormatException('Not a web page');
    final open =
        await launchUrl(url, mode: LaunchMode.inAppBrowserView) ||
        await launchUrl(url, mode: LaunchMode.externalApplication);
    if (open) return true;
  } catch (_) {
    // Said below: there is nothing to do but try again.
  }
  if (context.mounted) {
    hueToast(context, 'Could not open ${link.partner}. Try again.');
  }
  return false;
}

/// The partners that sell something. They open on their own page: prices,
/// times and reviews are only right there.
class BookWith extends ConsumerStatefulWidget {
  const BookWith({
    super.key,
    required this.links,
    required this.surface,
    this.title = 'Book it on',
    this.after = '',
    this.tripId = '',
    this.itemId = '',
    this.compact = false,
  });

  /// A plain row each, where something else is on the page too.
  final bool compact;
  final List<BookingLink> links;

  /// Which screen this is on, for the click count.
  final String surface;
  final String title;

  /// Shown once a partner was opened: what to do when it is booked.
  final String after;
  final String tripId;
  final String itemId;

  @override
  ConsumerState<BookWith> createState() => _BookWithState();
}

class _BookWithState extends ConsumerState<BookWith> {
  String _opened = '';
  String _opening = '';

  Future<void> _open(BookingLink link) async {
    if (_opening.isNotEmpty) return;
    setState(() => _opening = link.partner);
    final ok = await openPartner(
      context,
      ref,
      link,
      surface: widget.surface,
      tripId: widget.tripId,
      itemId: widget.itemId,
    );
    if (!mounted) return;
    setState(() {
      _opening = '';
      if (ok) _opened = link.partner;
    });
  }

  Widget _mark(BookingLink link, Widget idle) => SizedBox.square(
    dimension: 20,
    child: _opening == link.partner
        ? CircularProgressIndicator(strokeWidth: 2, color: Hue.ink2)
        : idle,
  );

  /// The one we work with, large: what they have, and one clear button.
  Widget _featured(BookingLink link) => HueCard(
    key: ValueKey('featured ${link.partner}'),
    padding: EdgeInsets.zero,
    onTap: () => _open(link),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PartnerMark(link.partner, size: 46),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          link.partner,
                          style: Hue.body(17, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          link.note,
                          style: Hue.body(13, color: Hue.muted, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Hue.brand,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        seeOn(link),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(
                          15,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _opening == link.partner
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.open_in_new_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _row(BookingLink link, {required bool divider}) => InkWell(
    onTap: () => _open(link),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: divider ? Border(top: BorderSide(color: Hue.hair)) : null,
      ),
      child: Row(
        children: [
          PartnerMark(link.partner, size: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  link.partner,
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 1),
                Text(
                  link.note,
                  style: Hue.body(13, color: Hue.muted, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _mark(
            link,
            Icon(Icons.open_in_new_rounded, size: 20, color: Hue.ink2),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final first = widget.compact
        ? null
        : widget.links.where((l) => l.affiliate).firstOrNull;
    final rest = widget.links.where((l) => l != first).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final link in widget.links)
          if (link.card.isNotEmpty && !widget.compact)
            PriceCard(
              link: link,
              surface: widget.surface,
              tripId: widget.tripId,
              itemId: widget.itemId,
            ),
        Text(widget.title.toUpperCase(), style: Hue.label()),
        const SizedBox(height: 10),
        if (first != null) ...[_featured(first), const SizedBox(height: 14)],
        if (rest.isNotEmpty) ...[
          if (first != null) ...[
            Text('Or look on', style: Hue.body(13, color: Hue.muted)),
            const SizedBox(height: 8),
          ],
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                for (final (i, l) in rest.indexed) _row(l, divider: i > 0),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          [
            'You see live prices and pay on their site.',
            if (widget.links.any((l) => l.affiliate)) partnerDisclosure,
          ].join(' '),
          style: Hue.body(12, color: Hue.muted, height: 1.4),
        ),
        if (widget.links.any((l) => l.affiliate))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => openLegal('affiliate-disclosure'),
              child: Text(
                'How partner links work',
                style: Hue.body(12, weight: FontWeight.w600, color: Hue.link),
              ),
            ),
          ),
        if (_opened.isNotEmpty && widget.after.isNotEmpty) ...[
          const SizedBox(height: 10),
          HueCard(
            color: Hue.mint,
            padding: const EdgeInsets.all(12),
            child: Text(
              'Booked on $_opened? ${widget.after}',
              style: Hue.body(
                14,
                weight: FontWeight.w600,
                color: Hue.green,
                height: 1.4,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The one to put first: Travelhues earns there. Otherwise the first we have.
BookingLink? featuredLink(List<BookingLink> links) =>
    links.where((l) => l.affiliate).firstOrNull ?? links.firstOrNull;

/// What they find behind the button.
String seeOn(BookingLink link) => switch ('${link.go['vertical']}') {
  'activity' => 'See dates and prices',
  'stay' || 'hotel' => 'See rooms and prices',
  'flight' => 'See flights and prices',
  _ => 'Open ${link.partner}',
};

Color partnerColor(String partner) => switch (partner) {
  'Klook' => const Color(0xFFC94A00),
  'GetYourGuide' => const Color(0xFF1A2B49),
  'Viator' => const Color(0xFF1F6B4A),
  'Booking.com' => const Color(0xFF003B95),
  'Trip.com' => const Color(0xFF2B4FD0),
  'Skyscanner' => const Color(0xFF0B5FBF),
  'Aviasales' => const Color(0xFF1F5FD6),
  'Airalo' => const Color(0xFF9A4B00),
  'Savaari' => const Color(0xFF8A4B00),
  'Booking.com Taxi' => const Color(0xFF003B95),
  'BookMyForex' => const Color(0xFF7A3E00),
  _ => Hue.leaf,
};

/// The first letter in the partner's colour. Not their logo.
class PartnerMark extends StatelessWidget {
  const PartnerMark(this.partner, {super.key, this.size = 40});
  final String partner;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: partnerColor(partner),
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Text(
      partner.isEmpty ? '' : partner[0],
      textScaler: TextScaler.noScaling,
      style: Hue.body(
        size * 0.45,
        weight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}

/// One activity on its own: what it is like, then where to book it. What to do
/// with it here stays in reach.
Future<void> showThingSheet(
  BuildContext context, {
  required String title,
  required PlaceAsk about,
  required List<BookingLink> links,
  required String surface,
  required String action,
  required VoidCallback onAction,
  String tripId = '',
  List<Widget> more = const [],
}) => showHueSheet<void>(
  context,
  title: title,
  sub: '${about.place}, ${about.destination}',
  mark: SaveHeart(Wish.ask(about)),
  builder: (sheetContext, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PlaceAbout(ask: about),
      if (links.isNotEmpty) ...[
        const SizedBox(height: 20),
        BookWith(links: links, surface: surface, tripId: tripId),
      ],
      ...more,
    ],
  ),
  // Someone who only looks at a trip cannot add to it.
  footer: action.isEmpty
      ? null
      : (sheetContext) => HueButton(
          action,
          icon: Icons.add_rounded,
          onPressed: () {
            Navigator.of(sheetContext).pop();
            onAction();
          },
        ),
);
