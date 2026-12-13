import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/person.dart' show CountryItem;
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/purchase.dart';
import '../onboarding/onboarding_kit.dart';
import '../studio/studio_providers.dart';
import '../studio/studio_repository.dart';
import 'country_places.dart';
import 'place_search.dart';
import 'trip_destination.dart';
import 'trip_models.dart';
import 'trip_repository.dart';

/// Guided trip setup: destination, a ready plan or a blank one, dates,
/// getting there, then friends. Saved as a draft once the dates are set.
class TripSetupScreen extends ConsumerStatefulWidget {
  const TripSetupScreen({
    super.key,
    this.sourceStory,
    this.sourceItinerary,
    this.resumeSlug,
    this.country,
    this.place,
    this.lat,
    this.lng,
  });

  /// A story whose destination is picked for the first question. With
  /// [sourceItinerary], that plan is used too and setup starts at the dates.
  final String? sourceStory;
  final String? sourceItinerary;
  final String? resumeSlug;

  /// Two-letter code: the first question asks where in this country.
  final String? country;

  /// A place in [country] picked on the first question, such as Bali.
  final String? place;
  final double? lat;
  final double? lng;

  @override
  ConsumerState<TripSetupScreen> createState() => _TripSetupScreenState();
}

class _TripSetupScreenState extends ConsumerState<TripSetupScreen> {
  final _title = TextEditingController();
  final _origin = TextEditingController();
  final _friend = TextEditingController();
  TripPlace? _place;
  ReadyItinerary? _plan;
  var _scratch = false;
  var _step = 0;
  var _forward = true;
  var _days = 4;
  DateTime? _start;
  var _past = false;
  var _slug = '';
  var _pending = false;
  var _error = '';
  var _loadingPlans = false;
  var _plans = const <ReadyItinerary>[];
  var _applied = false;
  var _friendRole = TripRole.editor;
  List<TripMember> _members = const [];

  /// The country the first question asks about, as a two-letter code.
  var _countryCode = '';

  /// Bumped when a place arrives from a story, so the search box shows it.
  var _prefilled = 0;

  static const _questions = [
    'Where are you going?',
    'What should we call this trip?',
    'Where are you leaving from?',
    'How do you want to start?',
    'When do you leave?',
    'How many days?',
    'Have you booked the way there?',
    'How are you getting there?',
    'Want to invite a friend?',
  ];

  @override
  void initState() {
    super.initState();
    _countryCode = (widget.country ?? '').trim().toUpperCase();
    _pickGivenPlace();
    final story = widget.sourceStory;
    final plan = widget.sourceItinerary;
    if (story != null && story.isNotEmpty && (plan == null || plan.isEmpty)) {
      // Started from a destination: pick it on the first question.
      Future.microtask(_prefillPlace);
    }
    if (story != null && story.isNotEmpty && plan != null && plan.isNotEmpty) {
      _plan = ReadyItinerary(
        storySlug: story,
        itinerarySlug: plan,
        title: 'Selected plan',
        summary: '',
        coverUrl: '',
        dayCount: 0,
        priceInr: 0,
        purchaseOnly: false,
        free: true,
        owned: true,
        creatorName: '',
        match: 'exact',
      );
      _step = 4;
      Future.microtask(_prefillPlan);
    }
    final resume = widget.resumeSlug;
    if (resume != null && resume.isNotEmpty) {
      _slug = resume;
      _step = 6;
      Future.microtask(_resume);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _origin.dispose();
    _friend.dispose();
    super.dispose();
  }

  /// Started from a place in a country's list: pick it on the first question.
  void _pickGivenPlace() {
    final name = (widget.place ?? '').trim();
    if (name.isEmpty || _countryCode.isEmpty) return;
    final known = findKnownPlace(name, _countryCode);
    final lat = widget.lat ?? known?.lat;
    final lng = widget.lng ?? known?.lng;
    if (lat == null || lng == null) return;
    _place = TripPlace(name: name, country: _countryCode, lat: lat, lng: lng);
    _prefilled++;
    _title.text = '$name trip';
  }

  Future<void> _prefillPlace() async {
    final slug = widget.sourceStory;
    if (slug == null || slug.isEmpty) return;
    try {
      final story = await ref.read(contentRepositoryProvider).loadStory(slug);
      if (story == null || !mounted || story.destination.name.trim().isEmpty) return;
      final countries = await ref.read(openCountriesProvider.future).catchError((_) => const <CountryItem>[]);
      if (!mounted || _place != null) return;
      final country = findCountry(story.destination.country, countries);
      final code = country?.code.toUpperCase() ?? story.destination.country.toUpperCase();
      setState(() {
        _place = TripPlace(
          name: story.destination.name,
          country: code,
          lat: story.destination.lat,
          lng: story.destination.lng,
        );
        if (code.length == 2) _countryCode = code;
        _prefilled++;
        if (_title.text.trim().isEmpty) _title.text = '${story.destination.name} trip';
      });
    } catch (_) {
      // The search box still works; the person can pick the place themselves.
    }
  }

  /// "Where in Indonesia?" once the country is known.
  String _question(int step) {
    if (step != 0) return _questions[step];
    final countries = ref.watch(openCountriesProvider).value ?? const <CountryItem>[];
    final country = findCountry(_countryCode, countries);
    return whereQuestion(country?.name ?? '');
  }

  String _countryLabel(String raw) {
    final countries = ref.read(openCountriesProvider).value ?? const <CountryItem>[];
    return findCountry(raw, countries)?.name ?? raw;
  }

  Future<void> _prefillPlan() async {
    final slug = widget.sourceStory;
    final planSlug = widget.sourceItinerary;
    if (slug == null || planSlug == null) return;
    try {
      final story = await ref.read(contentRepositoryProvider).loadStory(slug);
      if (story == null || !mounted) return;
      final match = story.itineraries.where((item) => item.slug == planSlug);
      final plan = match.isEmpty ? null : match.first;
      final days = plan == null || plan.dayCount < 1 ? _days : plan.dayCount.clamp(1, 30);
      setState(() {
        _place = TripPlace(
          name: story.destination.name,
          country: story.destination.country.toUpperCase(),
          lat: story.destination.lat,
          lng: story.destination.lng,
        );
        if (_title.text.trim().isEmpty && story.destination.name.isNotEmpty) {
          _title.text = '${story.destination.name} trip';
        }
        _days = days;
        if (plan != null) {
          _plan = ReadyItinerary(
            storySlug: slug,
            itinerarySlug: plan.slug,
            title: plan.title,
            summary: plan.summary,
            coverUrl: plan.coverUrl,
            dayCount: days,
            priceInr: plan.priceInr,
            purchaseOnly: plan.purchaseOnly,
            free: !plan.purchaseOnly,
            owned: true,
            creatorName: story.creator.displayName,
            match: 'exact',
          );
        }
      });
    } catch (_) {
      // The dates step still works with the selected slugs.
    }
  }

  Future<void> _resume() async {
    try {
      final info = await ref.read(tripRepositoryProvider).trip(_slug);
      final stories = await ref.read(myStoriesProvider.future);
      final story = stories.where((item) => item.slug == _slug).firstOrNull;
      if (!mounted) return;
      setState(() {
        _title.text = info.title;
        _members = info.members;
        // A trip left without an itinerary is planned by hand at the end.
        if (story != null && story.itineraries.where((p) => !p.archived).isEmpty) _scratch = true;
        if (story != null) {
          _place = TripPlace(
            name: story.destination.name,
            country: story.destination.country.toUpperCase(),
            lat: story.destination.lat,
            lng: story.destination.lng,
          );
        }
        final details = info.details;
        if (details != null && details.startDate.isNotEmpty) {
          _start = DateTime.tryParse(details.startDate);
          _days = details.days;
          _origin.text = details.origin;
          _step = details.setupStep == 'invite' ? 8 : 6;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not reopen this trip'));
    }
  }

  Future<void> _loadPlans() async {
    final place = _place;
    if (place == null) return;
    setState(() {
      _loadingPlans = true;
      _error = '';
    });
    try {
      final plans = await ref.read(contentRepositoryProvider).loadDestinationItineraries(
            name: place.name,
            country: place.country,
            lat: place.lat,
            lng: place.lng,
          );
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _loadingPlans = false;
        final chosen = _plan;
        if (chosen != null) {
          final match = plans.where(
            (item) => item.storySlug == chosen.storySlug && item.itinerarySlug == chosen.itinerarySlug,
          );
          if (match.isNotEmpty) {
            _plan = match.first;
            if (_plan!.dayCount > 0) _days = _plan!.dayCount.clamp(1, 30);
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingPlans = false;
          _error = apiErrorMessage(e, 'Could not load plans');
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _start ?? now,
      firstDate: _past ? DateTime(now.year - 5) : DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 3),
    );
    if (day != null) setState(() => _start = day);
  }

  String _iso(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  Future<void> _ensureTrip() async {
    if (_slug.isNotEmpty) return;
    final place = _place;
    if (place == null) {
      setState(() => _error = 'Choose a destination');
      return;
    }
    final title = _title.text.trim().isEmpty ? '${place.name} trip' : _title.text.trim();
    if (title.length < 3) {
      setState(() => _error = 'Give the trip a title');
      return;
    }
    final slug = StudioRepository.slugify(title, 'trip');
    final story = await ref.read(studioRepositoryProvider).createStory({
      'slug': slug,
      'title': title,
      'summary': '',
      'coverUrl': '',
      'destination': {
        'name': place.name,
        'country': place.country,
        'lat': place.lat,
        'lng': place.lng,
      },
    });
    _slug = story.slug.isEmpty ? slug : story.slug;
    _title.text = title;
    refreshStudio(ref);
  }

  Future<void> _saveDates(String setupStep) async {
    final start = _start;
    if (start == null) {
      setState(() => _error = 'Choose a start date');
      return;
    }
    await ref.read(tripRepositoryProvider).saveDetails(_slug, {
      'startDate': _iso(start),
      'days': _days,
      'origin': _origin.text.trim(),
      'setupStep': setupStep,
      'allowPast': _past,
    });
  }

  Future<bool> _commit(String setupStep) async {
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await _ensureTrip();
      if (_slug.isEmpty || !mounted) return false;
      if (_start != null) {
        await _saveDates(setupStep);
        if (_error.isNotEmpty) return false;
      }
      final plan = _plan;
      if (plan != null && !_scratch && !_applied) {
        await ref.read(tripRepositoryProvider).applyItinerary(
              _slug,
              sourceStorySlug: plan.storySlug,
              itinerarySlug: plan.itinerarySlug,
              days: _days,
            );
        _applied = true;
      }
      refreshStudio(ref);
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the trip'));
      return false;
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _next() async {
    setState(() => _error = '');
    switch (_step) {
      case 0:
        if (_place == null) {
          setState(() => _error = 'Search and pick a destination');
          return;
        }
        if (_title.text.trim().isEmpty) _title.text = '${_place!.name} trip';
        _move(1);
        await _loadPlans();
        break;
      case 1:
        if (_title.text.trim().isEmpty && _place != null) _title.text = '${_place!.name} trip';
        if (_title.text.trim().length < 3) {
          setState(() => _error = 'Give the trip a title');
          return;
        }
        _move(2);
        break;
      case 2:
        _move(3);
        break;
      case 3:
        if (!_scratch && _plan == null) _scratch = true;
        if (_plan != null && _plan!.dayCount > 0) _days = _plan!.dayCount.clamp(1, 30);
        _move(4);
        break;
      case 4:
        if (_start == null) {
          setState(() => _error = 'Pick a date, or skip this');
          return;
        }
        _move(5);
        break;
      case 5:
        await _leaveDays(confirm: true);
        break;
      case 6:
        setState(() => _error = 'Choose one, or skip');
        break;
      case 8:
        await _finish();
        break;
    }
  }

  Future<void> _skip() async {
    setState(() => _error = '');
    switch (_step) {
      case 1:
        if (_place != null) _title.text = '${_place!.name} trip';
        _move(2);
        break;
      case 2:
        _origin.clear();
        _move(3);
        break;
      case 3:
        setState(() {
          _scratch = true;
          _plan = null;
        });
        _move(4);
        break;
      case 4:
        setState(() => _start = null);
        _move(5);
        break;
      case 5:
        await _leaveDays(confirm: false);
        break;
      case 6:
      case 7:
        final ok = await _commit('invite');
        if (ok && mounted) _move(8);
        break;
      case 8:
        await _finish();
        break;
    }
  }

  Future<void> _leaveDays({required bool confirm}) async {
    if (confirm && _plan != null && !_scratch && _plan!.dayCount > 0 && _days != _plan!.dayCount) {
      final keep = await _confirmDays();
      if (keep != true || !mounted) return;
    }
    final ok = await _commit('getting-there');
    if (ok && mounted) _move(6);
  }

  Future<void> _bookedTravel() async {
    final ok = await _commit('getting-there');
    if (ok && mounted) _move(7);
  }

  Future<void> _notYet() async {
    final ok = await _commit('getting-there');
    if (!ok || !mounted) return;
    try {
      await ref.read(tripRepositoryProvider).saveReservation(_slug, {
        'kind': 'other',
        'title': 'Book your travel',
        'status': 'to_book',
        'notes': 'Getting there is not booked yet.',
        'direction': 'outbound',
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save that'));
      return;
    }
    if (mounted) _move(8);
  }

  Future<void> _afterCommute() async {
    if (_start != null && _slug.isNotEmpty) {
      try {
        await _saveDates('invite');
      } catch (_) {}
    }
    if (mounted) _move(8);
  }

  void _move(int step, {bool forward = true}) {
    if (step == _step) return;
    HapticFeedback.selectionClick();
    setState(() {
      _forward = forward;
      _step = step;
      _error = '';
    });
  }

  Future<bool?> _confirmDays() {
    final planDays = _plan?.dayCount ?? _days;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Days do not match the plan'),
        content: Text(
          'This plan is $planDays days. Your trip is $_days. Extra plan days are left off, and extra trip days stay empty.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Change days')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Keep these days')),
        ],
      ),
    );
  }

  Future<void> _buy(ReadyItinerary plan) async {
    final done = await showPurchaseSheet(
      context,
      ref,
      storySlug: plan.storySlug,
      kind: 'itinerary',
      itemId: plan.itinerarySlug,
      title: plan.title,
      priceInr: plan.priceInr,
    );
    if (!done || !mounted) return;
    setState(() {
      _plan = ReadyItinerary(
        storySlug: plan.storySlug,
        itinerarySlug: plan.itinerarySlug,
        title: plan.title,
        summary: plan.summary,
        coverUrl: plan.coverUrl,
        dayCount: plan.dayCount,
        priceInr: plan.priceInr,
        purchaseOnly: true,
        free: false,
        owned: true,
        creatorName: plan.creatorName,
        match: plan.match,
      );
      _scratch = false;
      if (plan.dayCount > 0) _days = plan.dayCount.clamp(1, 30);
    });
    _move(4);
  }

  Future<void> _addFriend() async {
    final name = _friend.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final info = await ref.read(tripRepositoryProvider).addMember(
            _slug,
            username: name,
            role: _friendRole,
          );
      if (!mounted) return;
      setState(() {
        _members = info.members;
        _friend.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not add them'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _shareInvite() async {
    setState(() => _pending = true);
    try {
      final invite = await ref.read(tripRepositoryProvider).createInvite(_slug, role: _friendRole);
      if (!mounted) return;
      await Share.share('Join my trip on TravelHues: ${invite.url}');
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not create an invite'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _finish() async {
    final ok = await _commit('done');
    if (!ok || !mounted) return;
    final router = GoRouter.of(context);
    router.go('/plans/$_slug');
    if (_scratch) {
      // Planning it themselves: straight into the itinerary builder, with the
      // trip behind it.
      router.push('/plans/$_slug/plans/new?days=$_days');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('New trip')),
        body: ThEmptyState(
          icon: Icons.luggage_outlined,
          title: 'Sign in to plan a trip',
          action: FilledButton(
            onPressed: () => context.push(signInThen(GoRouterState.of(context).uri.toString())),
            child: const Text('Sign in'),
          ),
        ),
      );
    }
    final last = _step == _questions.length - 1;
    final formStep = _step == 7;
    return Scaffold(
      appBar: AppBar(
        title: Text('${_step + 1} of ${_questions.length}'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_step > 0) {
              _move(_step - 1, forward: false);
            } else if (context.canPop()) {
              context.pop();
            } else {
              context.go('/plans');
            }
          },
        ),
      ),
      body: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: (_step + 1) / _questions.length),
            duration: ThMotion.medium,
            curve: ThMotion.outExpo,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 3,
              color: ThColors.primary,
              backgroundColor: ThColors.border,
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: ThMotion.reduced(context) ? Duration.zero : ThMotion.medium,
              switchInCurve: ThMotion.outExpo,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [
                  for (final old in previous) IgnorePointer(child: old),
                  ?current,
                ],
              ),
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: Offset(0, _forward ? 0.08 : -0.08),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: ListView(
                key: ValueKey(_step),
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                children: [
                  Text(
                    _question(_step),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          letterSpacing: -0.4,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(_hint, style: const TextStyle(color: ThColors.muted, height: 1.4, fontSize: 16)),
                  const SizedBox(height: 28),
                  ..._page(),
                ],
              ),
            ),
          ),
          if (!formStep)
            Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 12 + MediaQuery.paddingOf(context).bottom),
              child: Column(
                children: [
                  if (_error.isNotEmpty) ...[
                    Text(_error, style: const TextStyle(color: ThColors.primary)),
                    const SizedBox(height: 8),
                  ],
                  PendingButton(
                    label: last ? 'Open the trip' : 'OK',
                    pendingLabel: 'Saving',
                    pending: _pending,
                    onPressed: _next,
                  ),
                  if (_step != 0)
                    TextButton(onPressed: _pending ? null : _skip, child: const Text('Skip')),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String get _hint => switch (_step) {
        0 => _place != null
            ? 'Picked for you. Search to choose somewhere else.'
            : 'Search a city or region. This is the one answer the trip needs.',
        1 => _place == null ? 'A short name is enough.' : 'Suggested from ${_place!.name}. Change it, or skip.',
        2 => 'The city you are leaving from. Skip if you are not sure.',
        3 => 'Use a plan you unlocked, or start with an empty trip.',
        4 => 'You can log a trip that already happened.',
        5 => 'From 1 to 30. Skip keeps what you see.',
        6 => 'Yes opens the ticket. Not yet leaves a reminder.',
        7 => 'Add what you know. Skip if you would rather do this later.',
        _ => 'Up to two friends. They can edit, or only follow along.',
      };

  List<Widget> _page() => switch (_step) {
        0 => [
            PlaceSearchField(
              key: ValueKey('where-$_prefilled'),
              initialText: _place?.name ?? '',
              autofocus: _place == null,
              onlyCountry: _countryCode,
              hint: _countryCode.isEmpty ? 'Search a city or region' : 'Search a place in ${_countryLabel(_countryCode)}',
              onText: (_) {
                if (_place != null) setState(() => _place = null);
              },
              onPlace: (place) => setState(() {
                _place = place;
                if (_title.text.trim().isEmpty) _title.text = '${place.name} trip';
              }),
            ),
            if (_place != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _ChoiceCard(
                  selected: true,
                  icon: Icons.place_rounded,
                  title: _place!.name,
                  subtitle: _countryLabel(_place!.country),
                  action: 'Selected',
                  onTap: _next,
                ),
              ),
          ],
        1 => [
            StepField(
              controller: _title,
              label: 'Title',
              hint: _place == null ? 'Goa with the cousins' : '${_place!.name} trip',
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: _next,
            ),
          ],
        2 => [
            PlaceSearchField(
              initialText: _origin.text,
              hint: 'Search a city',
              onText: (value) => _origin.text = value,
              onPlace: (place) {
                _origin.text = place.name;
                setState(() {});
              },
            ),
          ],
        3 => _startChoices(),
        4 => _when(),
        5 => _daysPage(),
        6 => _commuteAsk(),
        7 => [
            _GettingThere(slug: _slug, start: _start, onSaved: _afterCommute),
          ],
        _ => _friends(),
      };

  void _chooseScratch() {
    setState(() {
      _scratch = true;
      _plan = null;
    });
    _move(4);
  }

  void _choosePlan(ReadyItinerary plan) {
    setState(() {
      _plan = plan;
      _scratch = false;
      if (plan.dayCount > 0) _days = plan.dayCount.clamp(1, 30);
    });
    _move(4);
  }

  List<Widget> _startChoices() {
    final owned = _plans.where((item) => item.owned && !item.free).toList();
    final ready = _plans.where((item) => !item.owned || item.free).toList();
    return [
      _ChoiceCard(
        selected: _scratch,
        icon: Icons.edit_outlined,
        title: 'Plan it myself',
        subtitle: 'Build your own day-by-day itinerary once the trip is set up.',
        action: _scratch ? 'Selected' : 'Plan myself',
        onTap: _chooseScratch,
      ),
      if (_loadingPlans)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('Looking for plans for this place…', style: TextStyle(color: ThColors.muted)),
        )
      else if (_plans.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('No ready-made plans for this destination yet.', style: TextStyle(color: ThColors.muted)),
        ),
      if (owned.isNotEmpty) ...[
        const Text('Yours', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final plan in owned) _planTile(plan),
      ],
      if (ready.isNotEmpty) ...[
        const SizedBox(height: 8),
        const Text('Ready-made plans', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final plan in ready) _planTile(plan),
      ],
    ];
  }

  Widget _planTile(ReadyItinerary plan) {
    final selected = !_scratch && _plan?.storySlug == plan.storySlug && _plan?.itinerarySlug == plan.itinerarySlug;
    final canUse = plan.owned || plan.free;
    return _ChoiceCard(
      selected: selected,
      icon: Icons.map_outlined,
      title: plan.title,
      subtitle: [
        if (plan.creatorName.isNotEmpty) plan.creatorName,
        if (plan.dayCount > 0) '${plan.dayCount} days',
        if (plan.match == 'nearby') 'Nearby',
        if (plan.free) 'Free',
        if (!plan.free && !plan.owned) formatInr(plan.priceInr),
        if (plan.owned && !plan.free) 'Unlocked',
      ].join(' · '),
      action: canUse ? (selected ? 'Using' : 'Use') : 'Buy',
      onTap: () {
        if (!canUse) {
          _buy(plan);
          return;
        }
        _choosePlan(plan);
      },
    );
  }

  List<Widget> _when() {
    final start = _start;
    final range = start == null ? 'Pick a date' : _short(start);
    return [
      _ChoiceCard(
        selected: start != null,
        icon: Icons.calendar_today_rounded,
        title: 'Start date',
        subtitle: range,
        action: start == null ? 'Pick' : 'Change',
        onTap: _pickDate,
      ),
      const SizedBox(height: 4),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('This trip already happened'),
        value: _past,
        onChanged: (value) {
          HapticFeedback.selectionClick();
          setState(() => _past = value);
        },
      ),
    ];
  }

  List<Widget> _daysPage() {
    final start = _start;
    final end = start?.add(Duration(days: _days - 1));
    return [
      if (start != null && end != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('${_short(start)} to ${_short(end)} · ${_days - 1} nights', style: const TextStyle(color: ThColors.muted)),
        ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: ThShadows.soft,
        ),
        child: Row(
          children: [
            const SizedBox(width: 8),
            const Text('Days', style: TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            IconButton(
              onPressed: _days > 1
                  ? () {
                      HapticFeedback.selectionClick();
                      setState(() => _days -= 1);
                    }
                  : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            AnimatedSwitcher(
              duration: ThMotion.fast,
              transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
              child: Text(
                '$_days',
                key: ValueKey(_days),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22),
              ),
            ),
            IconButton(
              onPressed: _days < 30
                  ? () {
                      HapticFeedback.selectionClick();
                      setState(() => _days += 1);
                    }
                  : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _commuteAsk() {
    return [
      _ChoiceCard(
        selected: false,
        icon: Icons.confirmation_number_outlined,
        title: 'Yes',
        subtitle: 'I have a ticket or a plan for the road.',
        action: 'Add it',
        onTap: _bookedTravel,
      ),
      _ChoiceCard(
        selected: false,
        icon: Icons.hourglass_empty_rounded,
        title: 'Not yet',
        subtitle: 'Leave a reminder to book it.',
        action: 'Remind me',
        onTap: _notYet,
      ),
    ];
  }

  List<Widget> _friends() {
    return [
      if (_members.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(_members.map((m) => m.displayName).join(', ')),
        ),
      StepField(
        controller: _friend,
        label: 'Username',
        hint: '@asha',
        autofocus: false,
        textCapitalization: TextCapitalization.none,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Can edit'),
            selected: _friendRole == TripRole.editor,
            onSelected: (_) => setState(() => _friendRole = TripRole.editor),
          ),
          ChoiceChip(
            label: const Text('View only'),
            selected: _friendRole == TripRole.viewer,
            onSelected: (_) => setState(() => _friendRole = TripRole.viewer),
          ),
        ],
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _pending ? null : _addFriend, icon: const Icon(Icons.person_add_alt_rounded), label: const Text('Add friend')),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _pending ? null : _shareInvite, icon: const Icon(Icons.ios_share_rounded), label: const Text('Share an invite link')),
      if (_error.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(_error, style: const TextStyle(color: ThColors.primary)),
      ],
    ];
  }

  String _short(DateTime day) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${day.day} ${months[day.month - 1]}';
  }
}

/// Outbound commute for a new trip. Saves a reservation, or a to-book task.
class _GettingThere extends ConsumerStatefulWidget {
  const _GettingThere({required this.slug, required this.start, required this.onSaved});

  final String slug;
  final DateTime? start;
  final VoidCallback onSaved;

  @override
  ConsumerState<_GettingThere> createState() => _GettingThereState();
}

class _GettingThereState extends ConsumerState<_GettingThere> {
  var _mode = 'flight';
  var _drive = 'self';
  var _return = false;
  var _pending = false;
  var _error = '';
  var _sample = false;
  final _pnr = TextEditingController();
  final _provider = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _pickup = TextEditingController();
  final _drop = TextEditingController();
  final _when = TextEditingController();
  final _minutes = TextEditingController();
  final _vehicle = TextEditingController();

  @override
  void dispose() {
    for (final c in [_pnr, _provider, _from, _to, _pickup, _drop, _when, _minutes, _vehicle]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _kind => _mode;

  Future<void> _lookup() async {
    if (_mode != 'train' && _mode != 'flight') return;
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final result = await ref.read(tripRepositoryProvider).lookupTransport(
            mode: _mode,
            pnr: _pnr.text.trim(),
            date: widget.start == null ? '' : _iso(widget.start!),
          );
      if (!mounted) return;
      final leg = result.leg;
      if (!result.available || leg == null) {
        setState(() => _error = 'PNR is saved. Live details are not connected yet, so fill them in.');
        return;
      }
      setState(() {
        _sample = true;
        _provider.text = leg['provider'] as String? ?? '';
        _from.text = leg['fromPlace'] as String? ?? '';
        _to.text = leg['toPlace'] as String? ?? '';
        _when.text = leg['startAt'] as String? ?? '';
        final minutes = (leg['details'] as Map?)?['minutes'];
        if (minutes != null) _minutes.text = '$minutes';
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not look that up'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _save({required String status}) async {
    if (widget.slug.isEmpty) return;
    setState(() {
      _pending = true;
      _error = '';
    });
    final repo = ref.read(tripRepositoryProvider);
    try {
      if (status != 'booked') {
        await repo.saveReservation(widget.slug, {
          'kind': 'other',
          'title': 'Book your travel',
          'status': status,
          'notes': status == 'skipped' ? 'Getting there was skipped for now.' : 'Getting there is not booked yet.',
          'direction': 'outbound',
        });
      } else {
        final title = _mode == 'drive'
            ? (_drive == 'rental' ? 'Rental to the trip' : 'Drive to the trip')
            : '${_mode[0].toUpperCase()}${_mode.substring(1)} ${_from.text.trim()} to ${_to.text.trim()}'.trim();
        await repo.saveReservation(widget.slug, {
          'kind': _kind,
          'title': title.isEmpty ? 'Getting there' : title,
          'provider': _provider.text.trim(),
          'confirmationCode': _pnr.text.trim(),
          'fromPlace': _from.text.trim(),
          'toPlace': _to.text.trim(),
          'location': _pickup.text.trim(),
          'startAt': _when.text.trim(),
          'status': 'booked',
          'direction': 'outbound',
          'source': _sample ? 'simulated_lookup' : 'manual',
          'notes': _drop.text.trim().isEmpty ? '' : 'Drop: ${_drop.text.trim()}',
          'details': {
            'pickup': _pickup.text.trim(),
            'dropoff': _drop.text.trim(),
            if (int.tryParse(_minutes.text.trim()) != null) 'minutes': int.parse(_minutes.text.trim()),
            if (_mode == 'drive') 'driveType': _drive,
            if (_vehicle.text.trim().isNotEmpty) 'vehicle': _vehicle.text.trim(),
            if (_sample) 'sample': true,
          },
        });
        if (_return) {
          await repo.saveReservation(widget.slug, {
            'kind': _kind,
            'title': 'Return ${_to.text.trim()} to ${_from.text.trim()}'.trim(),
            'provider': _provider.text.trim(),
            'fromPlace': _to.text.trim(),
            'toPlace': _from.text.trim(),
            'status': 'booked',
            'direction': 'return',
            'details': _mode == 'drive' ? {'driveType': _drive} : const {},
          });
        }
      }
      ref.invalidate(reservationsProvider(widget.slug));
      widget.onSaved();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save that'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  String _iso(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final mode in const [
              ('bus', Icons.directions_bus_outlined, 'Bus'),
              ('train', Icons.train_outlined, 'Train'),
              ('flight', Icons.flight_takeoff_rounded, 'Flight'),
              ('drive', Icons.directions_car_outlined, 'Drive'),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _ModeButton(
                    icon: mode.$2,
                    label: mode.$3,
                    selected: _mode == mode.$1,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _mode = mode.$1;
                        _sample = false;
                      });
                    },
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: ThMotion.medium,
          switchInCurve: ThMotion.outExpo,
          child: Column(
            key: ValueKey('$_mode-$_drive'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
        if (_mode == 'drive') ...[
          Row(
            children: [
              Expanded(
                child: _ModeButton(
                  icon: Icons.person_outline_rounded,
                  label: 'Self',
                  selected: _drive == 'self',
                  onTap: () => setState(() => _drive = 'self'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ModeButton(
                  icon: Icons.key_outlined,
                  label: 'Rental',
                  selected: _drive == 'rental',
                  onTap: () => setState(() => _drive = 'rental'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_mode == 'bus' || _mode == 'train' || _mode == 'flight' || _drive == 'rental')
          StepField(
            controller: _pnr,
            label: _mode == 'bus' ? 'PNR or ticket number' : 'PNR',
            autofocus: false,
            textCapitalization: TextCapitalization.characters,
          ),
        if (_mode == 'train' || _mode == 'flight') ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _pending ? null : _lookup, child: const Text('Fill from PNR')),
          if (_sample)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Sample details, verify before you travel.', style: TextStyle(color: ThColors.primary, fontWeight: FontWeight.w600)),
            ),
        ],
        const SizedBox(height: 12),
        StepField(controller: _provider, label: _mode == 'drive' && _drive == 'self' ? 'Vehicle' : 'Operator', autofocus: false),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: StepField(controller: _from, label: 'From', autofocus: false)),
            const SizedBox(width: 10),
            Expanded(child: StepField(controller: _to, label: 'To', autofocus: false)),
          ],
        ),
        const SizedBox(height: 12),
        if (_mode == 'bus' || _mode == 'drive') ...[
          StepField(controller: _pickup, label: _mode == 'bus' ? 'Pickup point' : 'Start location', autofocus: false),
          const SizedBox(height: 12),
          StepField(controller: _drop, label: 'Drop point', autofocus: false),
          const SizedBox(height: 12),
        ],
        StepField(
          controller: _when,
          label: _mode == 'bus' ? 'Pickup time' : 'Planned departure',
          hint: '2027-06-01T07:30',
          autofocus: false,
        ),
        const SizedBox(height: 12),
        StepField(
          controller: _minutes,
          label: 'Estimated minutes',
          autofocus: false,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Add a return leg'),
          value: _return,
          onChanged: (value) => setState(() => _return = value),
        ),
        if (_error.isNotEmpty) Text(_error, style: const TextStyle(color: ThColors.primary)),
        const SizedBox(height: 8),
        PendingButton(label: 'Save and continue', pendingLabel: 'Saving', pending: _pending, onPressed: () => _save(status: 'booked')),
        TextButton(onPressed: _pending ? null : () => _save(status: 'to_book'), child: const Text('Not booked yet')),
        TextButton(onPressed: _pending ? null : () => _save(status: 'skipped'), child: const Text('Skip for now')),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: ThMotion.medium,
          curve: ThMotion.out,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? ThColors.primary.withValues(alpha: 0.08) : ThColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? ThColors.primary : Colors.transparent, width: 1.5),
            boxShadow: ThShadows.soft,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: ThMotion.medium,
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected ? ThColors.primary : ThColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: selected ? Colors.white : ThColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(color: ThColors.muted, fontSize: 12.5, height: 1.3)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: ThMotion.fast,
                child: Text(
                  action,
                  key: ValueKey(action),
                  style: const TextStyle(fontWeight: FontWeight.w700, color: ThColors.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: ThMotion.medium,
        curve: ThMotion.spring,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? ThColors.primary : ThColors.card,
          borderRadius: BorderRadius.circular(16),
          boxShadow: selected ? ThShadows.soft : null,
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? Colors.white : ThColors.foreground, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : ThColors.foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
