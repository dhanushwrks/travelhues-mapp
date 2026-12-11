import 'package:flutter/material.dart';

import 'intro_mocks.dart';

/// Honest labelling: flip these when the feature actually ships and the
/// "Coming soon" tag on its slide disappears.
class IntroFlags {
  static const assistantLive = false;
  static const remindersLive = false;

  /// The first-run screen is a single welcome, shown once. Login does not
  /// replay it.
  static const showAfterEveryLogin = false;
}

/// The five-slide tour is no longer shown. The first open is the one-screen
/// welcome in intro_screen.dart. The slide copy stays here so it can be
/// brought back as a replay without rewriting it.

class IntroSlide {
  const IntroSlide({
    required this.title,
    required this.body,
    required this.tint,
    required this.accent,
    required this.mock,
    this.badge,
  });

  final String title;
  final String body;

  /// Soft wash behind the slide; the brand red stays on every button.
  final Color tint;

  /// Colour for the slide's own highlights and the route line.
  final Color accent;
  final String? badge;
  final Widget Function(bool active, Color accent) mock;
}

final introSlides = <IntroSlide>[
  IntroSlide(
    title: "Plan with people who've been there",
    body: 'Follow real itineraries and finds from travel creators, save the ones you love, and shape your own trip from them.',
    tint: const Color(0xFFA9D3DC),
    accent: const Color(0xFF1F6F80),
    mock: (active, accent) => ExpertsMock(active: active, accent: accent),
  ),
  IntroSlide(
    title: 'Everything for the trip, in one place',
    body: 'Flights, stays, tickets and finds sit together, so nothing is lost in screenshots and chats.',
    tint: const Color(0xFFF3D9A6),
    accent: const Color(0xFFB7791F),
    mock: (active, accent) => OnePlaceMock(active: active, accent: accent),
  ),
  IntroSlide(
    title: 'Travel together, split fairly',
    body: 'Invite friends, plan as a group, and keep shared expenses clear down to the rupee.',
    tint: const Color(0xFFBFE0C3),
    accent: const Color(0xFF2F7D4F),
    mock: (active, accent) => TogetherMock(active: active, accent: accent),
  ),
  IntroSlide(
    title: 'A trip assistant that knows your plan',
    body: 'Ask questions about your trip, and drop in a booking to have it filed for you.',
    tint: const Color(0xFFD3CBF0),
    accent: const Color(0xFF5B49B5),
    badge: IntroFlags.assistantLive ? null : 'Coming soon',
    mock: (active, accent) => AssistantMock(active: active, accent: accent),
  ),
  IntroSlide(
    title: 'Your day, one step at a time',
    body: "Follow a simple timeline of what's next, from the taxi to check-in to take-off.",
    tint: const Color(0xFFF6C3BC),
    accent: const Color(0xFFC92A2B),
    badge: IntroFlags.remindersLive ? null : 'Reminders coming soon',
    mock: (active, accent) => StepByStepMock(active: active, accent: accent),
  ),
];
