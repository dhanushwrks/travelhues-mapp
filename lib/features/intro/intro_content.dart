import 'package:flutter/material.dart';

import 'intro_mocks.dart';

class IntroFlags {
  /// True shows the tour after every login, for reviewing it. Otherwise only
  /// the first login gets it.
  static const showAfterEveryLogin = false;
}

/// One idea, with a small working picture of it. Only show what the app does
/// today.
class IntroSlide {
  const IntroSlide({
    required this.title,
    required this.body,
    required this.art,
    required this.demo,
  });

  final String title;
  final String body;

  /// A bundled picture, see [StockArt].
  final String art;

  /// Plays when its slide comes in front.
  final Widget Function(bool active) demo;
}

final introSlides = <IntroSlide>[
  IntroSlide(
    title: 'Say it, and it is planned',
    body: 'Tell Niya, our AI assistant, where and how long. Type it or speak. You can change any day.',
    art: 'japan',
    demo: (active) => PlanDemo(active: active),
  ),
  IntroSlide(
    title: 'Ask someone who has been there',
    body: 'Travel creators know the place. Use their itinerary, or build your trip with them.',
    art: 'bali',
    demo: (active) => ExpertsDemo(active: active),
  ),
  IntroSlide(
    title: 'See every day on the map',
    body:
        'What to do, how to get there and where you sleep, one day at a time.',
    art: 'krabi',
    demo: (active) => MapDemo(active: active),
  ),
  IntroSlide(
    title: 'Every booking in one place',
    body: 'Paste the email or add the ticket. Codes and times land on the right day.',
    art: 'lagoon',
    demo: (active) => BookingsDemo(active: active),
  ),
  IntroSlide(
    title: 'Go together, and go ready',
    body: 'Plan with the people coming. Visa steps, packing and local apps wait on one list.',
    art: 'songkran',
    demo: (active) => TogetherDemo(active: active),
  ),
];
