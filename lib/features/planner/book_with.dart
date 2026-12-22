import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'plan_extras.dart';
import 'planner_models.dart';

/// Klook and GetYourGuide for one activity. They open the partner's own page:
/// prices, times and reviews are only right there.
class BookWith extends StatefulWidget {
  const BookWith({
    super.key,
    required this.links,
    this.title = 'Book it on',
    this.after = '',
  });
  final List<BookingLink> links;
  final String title;

  /// Shown once a partner was opened: what to do when it is booked.
  final String after;

  @override
  State<BookWith> createState() => _BookWithState();
}

class _BookWithState extends State<BookWith> {
  String _opened = '';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.title.toUpperCase(), style: Hue.label()),
      const SizedBox(height: 8),
      for (final link in widget.links) ...[
        HueCard(
          padding: const EdgeInsets.all(12),
          onTap: () {
            setState(() => _opened = link.partner);
            openExternal(context, link.url);
          },
          child: Row(
            children: [
              PartnerMark(link.partner),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link.partner,
                      style: Hue.body(16, weight: FontWeight.w700),
                    ),
                    Text(
                      link.note,
                      style: Hue.body(13, color: Hue.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.open_in_new_rounded, size: 20, color: Hue.ink2),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
      Text(
        [
          'You see live prices and pay on their site.',
          if (widget.links.any((l) => l.affiliate)) 'Travelhues may earn a commission when you book, at no extra cost to you.',
        ].join(' '),
        style: Hue.body(12, color: Hue.muted, height: 1.4),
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
      color: switch (partner) {
        'Klook' => const Color(0xFFC94A00),
        'GetYourGuide' => const Color(0xFF1A2B49),
        _ => Hue.green,
      },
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

/// One activity on its own: where to book it, and what to do with it here.
Future<void> showThingSheet(
  BuildContext context, {
  required String title,
  required String place,
  required List<BookingLink> links,
  required String action,
  required VoidCallback onAction,
}) => showHueSheet<void>(
  context,
  title: title,
  sub: place,
  builder: (sheetContext, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BookWith(links: links),
      const SizedBox(height: 16),
      HueButton(
        action,
        icon: Icons.add_rounded,
        onPressed: () {
          Navigator.of(sheetContext).pop();
          onAction();
        },
      ),
    ],
  ),
);
