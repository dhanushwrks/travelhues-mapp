import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import 'planner_models.dart';

/// The top of Home for someone without a trip: a picture of a trip to take,
/// and the line to say your own. They belong together: the line suggests what
/// the picture shows, and its arrow plans that when nothing was typed.
///
/// The pictures change by themselves. Not while someone touches them or types,
/// not when they are out of sight, and never when the phone asks for less
/// motion or reads the screen aloud.
class HomeStart extends StatefulWidget {
  const HomeStart({super.key, required this.cards});

  /// Reasons to go now. Empty when they did not load: then only the line.
  final List<SeasonCard> cards;

  @override
  State<HomeStart> createState() => _HomeStartState();
}

class _HomeStartState extends State<HomeStart> {
  /// Long enough to read one.
  static const _look = Duration(seconds: 5);

  /// There is no end: after the last picture comes the first again. It opens
  /// far enough along to be swiped back too.
  late int _at = widget.cards.length < 2 ? 0 : widget.cards.length * 500;
  late final _pages = PageController(initialPage: _at);
  Timer? _next;
  bool _touching = false;
  bool _typing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wait();
  }

  @override
  void didUpdateWidget(HomeStart old) {
    super.didUpdateWidget(old);
    if (old.cards.length != widget.cards.length) _wait();
  }

  @override
  void dispose() {
    _next?.cancel();
    _pages.dispose();
    super.dispose();
  }

  /// The next picture comes after a look at this one. Off while another tab or
  /// page covers Home.
  void _wait() {
    _next?.cancel();
    if (widget.cards.length < 2 ||
        HueMotion.still(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    _next = Timer(_look, _turn);
  }

  void _turn() {
    if (!mounted) return;
    if (_touching || _typing || !_pages.hasClients || !_inSight) {
      return _wait();
    }
    // Arriving there starts the next wait.
    _pages.nextPage(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOutCubic,
    );
  }

  /// Is the middle of the picture on the screen?
  bool get _inSight {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final middle = box.localToGlobal(Offset(0, box.size.height / 2)).dy;
    return middle > 0 && middle < MediaQuery.sizeOf(context).height;
  }

  void _touch(bool on) {
    _touching = on;
    if (!on) _wait();
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    if (cards.isEmpty) return const TripLine();
    final at = _at % cards.length;
    final now = cards[at];
    return Listener(
      onPointerDown: (_) => _touch(true),
      onPointerUp: (_) => _touch(false),
      onPointerCancel: (_) => _touch(false),
      child: Stack(
        children: [
          Padding(
            // The line lies half over the lower edge.
            padding: const EdgeInsets.only(bottom: TripLine.height / 2),
            child: SizedBox(
              // Room for larger letters.
              height: 268 + MediaQuery.textScalerOf(context).scale(96),
              child: Material(
                color: Hue.panel,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: _pages,
                      itemCount: cards.length < 2 ? cards.length : null,
                      onPageChanged: (i) {
                        setState(() => _at = i);
                        _wait();
                      },
                      itemBuilder: (_, i) => _Scene(cards[i % cards.length]),
                    ),
                    if (cards.length > 1)
                      Positioned(
                        right: 14,
                        top: 14,
                        child: IgnorePointer(
                          child: _Marks(count: cards.length, at: at),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 0,
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (on) {
                _typing = on;
                if (!on) _wait();
              },
              child: TripLine(
                hint: '${now.days} days in ${now.country}',
                suggested: now.start,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Scene extends StatelessWidget {
  const _Scene(this.card);
  final SeasonCard card;

  /// "Plan your trip to Japan to see the cherry blossoms" is said here as
  /// "Japan", and under it "To see the cherry blossoms".
  String get _why {
    final start = 'Plan your trip to ${card.country} ';
    final why = card.title.startsWith(start)
        ? card.title.substring(start.length)
        : card.title;
    return why.isEmpty ? '' : why[0].toUpperCase() + why.substring(1);
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push(card.start),
    child: Stack(
      fit: StackFit.expand,
      children: [
        HueDrift(child: StockArt(card.cover)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.4, 0.68, 1],
              colors: [Color(0x0012232A), Color(0xB312232A), Color(0xF212232A)],
            ),
          ),
        ),
        Positioned(
          left: 14,
          top: 14,
          right: 126,
          child: Align(
            alignment: Alignment.centerLeft,
            child: HueBadge(card.when),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          bottom: TripLine.height / 2 + 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  card.country,
                  style: Hue.display(42, color: Colors.white, height: 1.1),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _why,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(17, color: Colors.white, height: 1.3),
              ),
              const SizedBox(height: 8),
              Text(
                'From about ${formatInr(card.from)} a person, flights extra',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(13, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Which picture this is, on a ground like the badge beside it: skies are pale
/// or dark.
class _Marks extends StatelessWidget {
  const _Marks({required this.count, required this.at});
  final int count;
  final int at;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${at + 1} of $count',
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: Hue.white,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: HueMotion.of(context),
                width: i == at ? 14 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: i == at ? Hue.brand : Hue.line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// One line to type or say a trip in. Niya reads it on the next page.
class TripLine extends StatefulWidget {
  const TripLine({
    super.key,
    this.hint = '5 days in Bali with friends',
    this.suggested = '/trips/new',
  });

  final String hint;

  /// Where the arrow goes when nothing was typed.
  final String suggested;

  static const height = 60.0;

  @override
  State<TripLine> createState() => _TripLineState();
}

class _TripLineState extends State<TripLine> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go() {
    FocusManager.instance.primaryFocus?.unfocus();
    final wish = _text.text.trim();
    context.push(
      wish.isEmpty
          ? widget.suggested
          : '/trips/new?wish=${Uri.encodeQueryComponent(wish)}',
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: TripLine.height),
    decoration: BoxDecoration(
      color: Hue.white,
      borderRadius: BorderRadius.circular(TripLine.height / 2),
      border: Border.all(color: Hue.line),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1F12232A),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    ),
    padding: const EdgeInsets.fromLTRB(20, 0, 7, 0),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _text,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _go(),
            maxLength: 300,
            style: Hue.body(16),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: Hue.body(16, color: Hue.muted),
              hintMaxLines: 1,
              counterText: '',
              filled: false,
              isCollapsed: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 18),
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              border: InputBorder.none,
            ),
          ),
        ),
        VoiceButton(controller: _text),
        IconButton(
          tooltip: 'Plan this trip',
          onPressed: _go,
          padding: EdgeInsets.zero,
          icon: const DecoratedBox(
            decoration: BoxDecoration(color: Hue.brand, shape: BoxShape.circle),
            child: SizedBox.square(
              dimension: 46,
              child: Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
