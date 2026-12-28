import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'travel_scenes.dart';

typedef PlayfulLine = ({String text, TravelScene scene});

/// Something to smile at while they wait, each with its own picture. Only
/// jokes: nothing here may sound like a real booking. The line under it says
/// what Niya is really doing.
const _anyTrip = <PlayfulLine>[
  (text: 'Packing your luggage', scene: .suitcase),
  (text: 'Looking for the other sock', scene: .sock),
  (text: 'Checking the passport. Then checking it again', scene: .passport),
  (text: 'Untangling your charger', scene: .cable),
  (text: 'Fluffing up the hotel pillows', scene: .hotel),
  (text: 'Asking the locals where they eat', scene: .noodles),
  (text: 'Leaving room for dessert', scene: .iceCream),
  (text: 'Practising your holiday face', scene: .holidayFace),
  (text: 'Writing your out of office reply', scene: .laptop),
  (text: 'Telling the sun you are coming', scene: .beach),
];

const _byAir = <PlayfulLine>[
  (text: 'Getting your jet ready', scene: .plane),
  (text: 'Bargaining for the window seat', scene: .window),
];

const _byRoad = <PlayfulLine>[
  (text: 'Filling up the tank', scene: .car),
  (text: 'Fighting over the road trip playlist', scene: .car),
];

const _byRail = <PlayfulLine>[
  (text: 'Calling dibs on the window seat', scene: .train),
  (text: 'Waiting for the chai to come round', scene: .train),
];

const _changes = <PlayfulLine>[
  (text: 'Shuffling the days like cards', scene: .days),
  (text: 'Unpacking and packing again', scene: .suitcase),
  (text: 'Bribing the itinerary with ice cream', scene: .iceCream),
  (text: 'Checking the passport, just in case', scene: .passport),
  (text: 'Practising a surprised face', scene: .holidayFace),
];

/// For a trip they have been on already.
const _backHome = <PlayfulLine>[
  (text: 'Shaking the sand out of your shoes', scene: .beach),
  (text: 'Finding the other sock, at last', scene: .sock),
  (text: 'Unpacking the good parts first', scene: .suitcase),
  (text: 'Still thinking about that dessert', scene: .iceCream),
  (text: 'Still thinking about those noodles too', scene: .noodles),
  (text: 'Putting your days back in order', scene: .days),
  (text: 'Keeping the holiday face on', scene: .holidayFace),
];

/// The lines for this wait: about how they travel, or about the change.
List<PlayfulLine> playfulLines(Answers a, {bool changing = false}) => [
  if (changing)
    ..._changes
  else if (a.isPast)
    ..._backHome
  else ...[
    ...switch (a.getting.mode) {
      'Drive' || 'Taxi' || 'Bus' => _byRoad,
      'Train' => _byRail,
      _ => _byAir,
    },
    ..._anyTrip,
  ],
];

/// Covers the whole screen while Niya writes or changes a plan: a playful line
/// with its own moving picture, for any trip. It says honestly how long it can
/// take and never shows a made-up percentage.
class WritingPage extends StatefulWidget {
  const WritingPage({super.key, required this.answers, this.change = ''});
  final Answers answers;

  /// What they asked to change; empty for a new plan.
  final String change;

  @override
  State<WritingPage> createState() => _WritingPageState();
}

class _WritingPageState extends State<WritingPage> {
  late final Timer _timer;

  /// In another order every time.
  late final _lines = playfulLines(
    widget.answers,
    changing: widget.change.isNotEmpty,
  )..shuffle();
  int _at = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => setState(() => _at++),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  static const _night = Color(0xFF0F191E);

  @override
  Widget build(BuildContext context) {
    final changing = widget.change.isNotEmpty;
    final been = widget.answers.isPast;
    final steps = [
      changing
          ? 'Reading what you want to change'
          : been
          ? 'Reading what you told us'
          : 'Reading what you want from the trip',
      'Putting the places in order',
      been
          ? 'Putting what you did on each day'
          : 'Choosing things to do each day',
      'Still going. It can take up to a minute',
    ];
    final line = _lines[_at % _lines.length];
    final step = steps[_at.clamp(0, steps.length - 1)];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _night,
        body: DecoratedBox(
          // A soft light behind the picture.
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.1),
              radius: 1,
              colors: [Color(0xFF28444E), _night],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HueRoundButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: 'Back',
                    dark: true,
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    changing
                        ? 'Changing your plan'
                        : been
                        ? 'Your trip to ${widget.answers.where}'
                        : 'Planning ${widget.answers.where}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.display(27, color: Colors.white),
                  ),
                  if (changing)
                    Text(
                      widget.change,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(14, color: Colors.white70),
                    ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) =>
                          box.maxWidth > box.maxHeight * 1.4
                          // A phone on its side: next to each other.
                          ? Row(
                              children: [
                                _picture(line, box.maxHeight),
                                const SizedBox(width: 24),
                                Expanded(child: _words(line, step)),
                              ],
                            )
                          : Column(
                              children: [
                                Expanded(
                                  child: Center(child: _picture(line, 340)),
                                ),
                                const SizedBox(height: 16),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: box.maxHeight * 0.5,
                                  ),
                                  child: _words(line, step),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _picture(PlayfulLine line, double most) => ExcludeSemantics(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: most, maxHeight: most),
      child: TravelRing(
        child: AnimatedSwitcher(
          duration: HueMotion.of(context, const Duration(milliseconds: 500)),
          switchInCurve: HueMotion.curve,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, run) => FadeTransition(
            opacity: run,
            child: ScaleTransition(
              scale: Tween(begin: 0.86, end: 1.0).animate(run),
              child: child,
            ),
          ),
          child: TravelPicture(line.scene, key: ValueKey(line.text)),
        ),
      ),
    ),
  );

  // Only scrolls with very large words on a small phone.
  Widget _words(PlayfulLine line, String step) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Room for two lines, so the picture does not jump.
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.textScalerOf(context).scale(24) * 2.6,
          ),
          child: HueSwap(
            id: line.text,
            duration: const Duration(milliseconds: 500),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                line.text,
                textAlign: TextAlign.center,
                style: Hue.display(24, color: Colors.white, height: 1.25),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.auto_awesome_rounded, size: 18, color: Hue.peach),
            const SizedBox(width: 10),
            Flexible(
              child: Semantics(
                liveRegion: true,
                child: HueSwap(
                  id: step,
                  child: Text(
                    step,
                    style: Hue.body(
                      14,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
