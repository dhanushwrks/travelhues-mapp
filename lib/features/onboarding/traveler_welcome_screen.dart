import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/people_repository.dart';
import '../account/account_kit.dart';
import '../account/account_screen.dart';
import '../explore/explore_screen.dart';
import 'onboarding_kit.dart';
import 'waitlist_screen.dart' show allCountriesProvider;

/// First-run flow for a new traveler: interests, where they have been, passport
/// (visa rules depend on it), then a home airport so flight searches start from
/// their city. Every step can be skipped; the passport then defaults to Indian.
class TravelerWelcomeScreen extends ConsumerStatefulWidget {
  const TravelerWelcomeScreen({super.key, this.onlyNew = false});

  /// After a sign-in: someone we already know goes straight to Home.
  final bool onlyNew;

  @override
  ConsumerState<TravelerWelcomeScreen> createState() =>
      _TravelerWelcomeScreenState();
}

class _TravelerWelcomeScreenState extends ConsumerState<TravelerWelcomeScreen> {
  var _step = 0;
  var _pending = false;
  var _done = false;
  var _error = '';
  final _hobbies = <String>{};
  final _been = <String>{};
  var _airport = '';
  var _passport = 'IN';

  /// Set once we know this person is new.
  late var _new = !widget.onlyNew;

  static const _interests = <(String, IconData)>[
    ('Food', Icons.ramen_dining_outlined),
    ('Beaches', Icons.beach_access_outlined),
    ('Temples', Icons.temple_buddhist_outlined),
    ('Hiking', Icons.hiking_rounded),
    ('Cafes', Icons.local_cafe_outlined),
    ('Markets', Icons.storefront_outlined),
    ('Photography', Icons.photo_camera_outlined),
    ('Road trips', Icons.directions_car_outlined),
    ('Heritage', Icons.account_balance_outlined),
    ('Wildlife', Icons.pets_outlined),
    ('Boats', Icons.sailing_outlined),
    ('Walking', Icons.directions_walk_rounded),
  ];

  static const _passports = [
    ('IN', 'India', '🇮🇳'),
    ('AE', 'United Arab Emirates', '🇦🇪'),
    ('GB', 'United Kingdom', '🇬🇧'),
    ('US', 'United States', '🇺🇸'),
    ('SG', 'Singapore', '🇸🇬'),
    ('AU', 'Australia', '🇦🇺'),
    ('CA', 'Canada', '🇨🇦'),
  ];

  /// Where travellers from India go most. Everywhere else is in the search.
  static const _popular = [
    ('TH', 'Thailand', '🇹🇭'),
    ('AE', 'UAE', '🇦🇪'),
    ('SG', 'Singapore', '🇸🇬'),
    ('MY', 'Malaysia', '🇲🇾'),
    ('ID', 'Indonesia', '🇮🇩'),
    ('VN', 'Vietnam', '🇻🇳'),
    ('LK', 'Sri Lanka', '🇱🇰'),
    ('NP', 'Nepal', '🇳🇵'),
    ('MV', 'Maldives', '🇲🇻'),
    ('JP', 'Japan', '🇯🇵'),
    ('GB', 'UK', '🇬🇧'),
    ('US', 'USA', '🇺🇸'),
  ];

  static const _steps = 4;

  void _back() {
    if (_step == 0) {
      context.go('/');
      return;
    }
    setState(() {
      _step -= 1;
      _error = '';
    });
  }

  void _next() => _step < _steps - 1 ? setState(() => _step += 1) : _finish();

  Future<void> _finish() async {
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await ref.read(peopleRepositoryProvider).updateMe({
        if (_hobbies.isNotEmpty) 'hobbies': _hobbies.toList(),
        if (_been.isNotEmpty) 'countriesTraveled': _been.toList(),
        if (_airport.isNotEmpty) 'homeAirport': _airport,
        'country': _passport,
      });
      ref.invalidate(meProvider);
      ref.invalidate(exploreProvider);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = apiErrorMessage(e, 'Could not save that'));
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  /// Decides once whether the steps are needed.
  void _check() {
    final me = ref.watch(meProvider);
    if (me.isLoading) return;
    final person = me.asData?.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _new) return;
      person != null && person.country.isEmpty
          ? setState(() => _new = true)
          : context.go('/');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_new) {
      _check();
      return const ColoredBox(
        color: Hue.ground,
        child: Center(child: HueLogo(size: 56)),
      );
    }
    final first = ref.watch(sessionProvider).value?.firstName ?? 'there';
    if (_done) return _Ready(name: first);

    final (art, title, lead, body) = switch (_step) {
      0 => (
        'bali',
        first == 'there'
            ? 'What do you travel for?'
            : 'Hi $first, what do you travel for?',
        'Pick a few. Your ideas and trips start from them.',
        _interestGrid(),
      ),
      1 => (
        'tea',
        'Where have you been?',
        'Tap the countries. Only you see them.',
        _beenGrid(),
      ),
      2 => (
        'halong',
        'Which passport do you hold?',
        'Then we show the right visa steps, and by when to do them.',
        _passportList(),
      ),
      _ => (
        'sakura',
        'Where do you fly from?',
        'We fill it in when you look for flights.',
        _airportGrid(),
      ),
    };
    return _SetupPage(
      step: _step,
      steps: _steps,
      art: art,
      title: title,
      lead: lead,
      error: _error,
      busy: _pending,
      action: _step == _steps - 1 ? 'Finish' : 'Continue',
      onAction: _next,
      onSkip: _next,
      onBack: _back,
      child: body,
    );
  }

  Widget _interestGrid() => _Grid(
    columns: 3,
    children: [
      for (final (name, icon) in _interests)
        _Choice(
          label: name,
          selected: _hobbies.contains(name),
          onTap: () => setState(
            () => _hobbies.contains(name)
                ? _hobbies.remove(name)
                : _hobbies.add(name),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 26, color: Hue.link),
              const SizedBox(height: 8),
              Text(
                name,
                textAlign: TextAlign.center,
                style: Hue.body(13, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _beenGrid() {
    final all = ref.watch(allCountriesProvider).asData?.value ?? const [];
    final others = [
      for (final code in _been)
        if (_popular.every((c) => c.$1 != code))
          all
              .where((c) => c.code.toUpperCase() == code)
              .map((c) => (code, c.name, c.flag))
              .firstOrNull,
    ].nonNulls;
    final count = _been.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Grid(
          columns: 3,
          children: [
            for (final (code, name, flag) in [..._popular, ...others])
              _Choice(
                label: name,
                selected: _been.contains(code),
                onTap: () => setState(
                  () => _been.contains(code)
                      ? _been.remove(code)
                      : _been.add(code),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(flag, style: const TextStyle(fontSize: 26)),
                    const SizedBox(height: 6),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: Hue.body(13, weight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        HueButton(
          'Find another country',
          icon: Icons.search_rounded,
          secondary: true,
          onPressed: _findCountry,
        ),
        if (count > 0) ...[
          const SizedBox(height: 14),
          Text(
            count == 1 ? '1 country so far' : '$count countries so far',
            textAlign: TextAlign.center,
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
          ),
        ],
      ],
    );
  }

  Future<void> _findCountry() async {
    try {
      final all = await ref.read(allCountriesProvider.future);
      if (!mounted) return;
      final picked = await showCountrySheet(
        context,
        countries: all,
        selected: {..._been},
        multi: true,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _been
          ..clear()
          ..addAll(picked.map((code) => code.toUpperCase()));
      });
    } catch (e) {
      ref.invalidate(allCountriesProvider);
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Widget _passportList() => Column(
    children: [
      for (final (code, name, flag) in _passports)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _Choice(
            label: name,
            selected: _passport == code,
            onTap: () => setState(() => _passport = code),
            child: Row(
              children: [
                Text(flag, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    name,
                    style: Hue.body(15, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Another one? You can change it in Me.',
            style: Hue.body(13, color: Hue.muted),
          ),
        ),
      ),
    ],
  );

  Widget _airportGrid() => _Grid(
    columns: 2,
    children: [
      for (final (code, city) in homeAirports)
        _Choice(
          label: city,
          selected: _airport == code,
          onTap: () => setState(() => _airport = _airport == code ? '' : code),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(code, style: Hue.display(22)),
              const SizedBox(height: 2),
              Text(city, style: Hue.body(14, color: Hue.ink2)),
            ],
          ),
        ),
    ],
  );
}

/// One question under a picture, with the way on always in reach.
class _SetupPage extends StatelessWidget {
  const _SetupPage({
    required this.step,
    required this.steps,
    required this.art,
    required this.title,
    required this.lead,
    required this.error,
    required this.busy,
    required this.action,
    required this.onAction,
    required this.onSkip,
    required this.onBack,
    required this.child,
  });
  final int step;
  final int steps;
  final String art;
  final String title;
  final String lead;
  final String error;
  final bool busy;
  final String action;
  final VoidCallback onAction;
  final VoidCallback onSkip;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final tall = MediaQuery.sizeOf(context).height;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (left, _) {
        if (!left && !busy) onBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: Hue.ground,
          body: Column(
            children: [
              SizedBox(
                height: top + (tall * 0.17).clamp(96.0, 160.0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(32),
                      ),
                      child: AnimatedSwitcher(
                        duration: HueMotion.of(
                          context,
                          const Duration(milliseconds: 420),
                        ),
                        child: SizedBox.expand(
                          key: ValueKey(art),
                          child: StockArt(art),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 20,
                      top: top + 10,
                      child: Row(
                        children: [
                          HueRoundButton(
                            icon: Icons.arrow_back_ios_new_rounded,
                            label: 'Back',
                            onTap: busy ? () {} : onBack,
                          ),
                          const SizedBox(width: 16),
                          for (var i = 0; i < steps; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: AnimatedContainer(
                                duration: HueMotion.of(context),
                                height: 4,
                                decoration: BoxDecoration(
                                  color: i <= step
                                      ? Hue.ink
                                      : const Color(0x8CFFFFFF),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: HueSwap(
                  id: step,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: Hue.display(27, height: 1.18),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          lead,
                          style: Hue.body(15, color: Hue.ink2, height: 1.45),
                        ),
                        const SizedBox(height: 20),
                        child,
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  8 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HueProblem(error),
                    HueButton(action, busy: busy, onPressed: onAction),
                    TextButton(
                      onPressed: busy ? null : onSkip,
                      child: Text(
                        'Skip for now',
                        style: Hue.body(
                          14,
                          weight: FontWeight.w600,
                          color: Hue.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Equal tiles, as many side by side as fit the text size.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final side = big ? columns - 1 : columns;
    return LayoutBuilder(
      builder: (_, box) {
        final width = (box.maxWidth - 10 * (side - 1)) / side;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in children) SizedBox(width: width, child: c),
          ],
        );
      },
    );
  }
}

/// Something to pick. Picked ones get the red outline and a tick.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: HuePress.around(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Stack(
          children: [
            AnimatedContainer(
              duration: HueMotion.of(context),
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: selected ? Hue.brandSoft : Hue.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? Hue.brand : Hue.line,
                  width: 1.5,
                ),
              ),
              child: child,
            ),
            Positioned(
              right: 9,
              top: 9,
              child: AnimatedScale(
                scale: selected ? 1 : 0,
                duration: HueMotion.of(context),
                curve: HueMotion.curve,
                child: const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: Hue.brand,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The end of the setup and the start of the first trip.
class _Ready extends StatelessWidget {
  const _Ready({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final tall = MediaQuery.sizeOf(context).height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Hue.ground,
        body: Column(
          children: [
            SizedBox(
              height: tall * 0.42,
              width: double.infinity,
              child: const ClipRRect(
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(36),
                ),
                child: ExcludeSemantics(child: StockArt('krabi')),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        name == 'there'
                            ? 'You are all set'
                            : 'You are all set, $name',
                        style: Hue.display(30, height: 1.15),
                      ),
                    ),
                    const SizedBox(height: 18),
                    for (final (icon, line) in const [
                      (
                        Icons.auto_awesome_rounded,
                        'Say where you want to go and get a plan',
                      ),
                      (
                        Icons.confirmation_number_outlined,
                        'Add the bookings you already have',
                      ),
                      (
                        Icons.group_outlined,
                        'Invite the people coming with you',
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          children: [
                            Icon(icon, size: 22, color: Hue.link),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                line,
                                style: Hue.body(15, height: 1.4),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                6,
                24,
                8 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                children: [
                  HueButton(
                    'Plan my first trip',
                    onPressed: () => context.go('/trips/new'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/'),
                    child: Text(
                      'Look around first',
                      style: Hue.body(
                        14,
                        weight: FontWeight.w600,
                        color: Hue.link,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
