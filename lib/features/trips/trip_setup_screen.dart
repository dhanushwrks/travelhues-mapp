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
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/purchase.dart';
import '../onboarding/onboarding_kit.dart';
import '../studio/studio_kit.dart';
import '../studio/studio_providers.dart';
import '../studio/studio_repository.dart';
import 'trip_models.dart';
import 'trip_repository.dart';

/// Guided trip setup: destination, a ready plan or a blank one, dates,
/// getting there, then friends. Saved as a draft once the dates are set.
class TripSetupScreen extends ConsumerStatefulWidget {
  const TripSetupScreen({super.key, this.sourceStory, this.sourceItinerary, this.resumeSlug});

  final String? sourceStory;
  final String? sourceItinerary;
  final String? resumeSlug;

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
  var _friendRole = TripRole.editor;
  List<TripMember> _members = const [];

  static const _labels = ['Where', 'Start', 'When', 'Getting there', 'Friends'];

  @override
  void initState() {
    super.initState();
    final story = widget.sourceStory;
    final plan = widget.sourceItinerary;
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
      _step = 2;
      Future.microtask(_prefillPlan);
    }
    final resume = widget.resumeSlug;
    if (resume != null && resume.isNotEmpty) {
      _slug = resume;
      _step = 3;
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
          _step = details.setupStep == 'invite' ? 4 : 3;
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
    final slug = _slugify(title);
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

  Future<void> _next() async {
    setState(() => _error = '');
    if (_step == 0) {
      if (_place == null) {
        setState(() => _error = 'Choose a destination');
        return;
      }
      if (_title.text.trim().isEmpty) _title.text = '${_place!.name} trip';
      _move(1);
      await _loadPlans();
      return;
    }
    if (_step == 1) {
      if (!_scratch && _plan == null) {
        setState(() => _error = 'Pick a plan, or build this trip from scratch');
        return;
      }
      if (_plan != null && _plan!.dayCount > 0) _days = _plan!.dayCount.clamp(1, 30);
      _move(2);
      return;
    }
    if (_step == 2) {
      if (_start == null) {
        setState(() => _error = 'Choose a start date');
        return;
      }
      if (_plan != null && _plan!.dayCount > 0 && _days != _plan!.dayCount) {
        final keep = await _confirmDays();
        if (keep != true || !mounted) return;
      }
      setState(() => _pending = true);
      try {
        await _ensureTrip();
        if (_slug.isEmpty) return;
        await _saveDates('getting-there');
        final plan = _plan;
        if (plan != null && !_scratch) {
          await ref.read(tripRepositoryProvider).applyItinerary(
                _slug,
                sourceStorySlug: plan.storySlug,
                itinerarySlug: plan.itinerarySlug,
                days: _days,
              );
        }
        refreshStudio(ref);
        if (mounted) _move(3);
      } catch (e) {
        if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the trip'));
      } finally {
        if (mounted) setState(() => _pending = false);
      }
      return;
    }
    if (_step == 3) {
      setState(() => _pending = true);
      try {
        await _saveDates('invite');
        if (mounted) _move(4);
      } catch (e) {
        if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save that'));
      } finally {
        if (mounted) setState(() => _pending = false);
      }
    }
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
    setState(() => _pending = true);
    try {
      await _saveDates('done');
      refreshStudio(ref);
      if (!mounted) return;
      context.go('/plans/$_slug');
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not finish setup'));
    } finally {
      if (mounted) setState(() => _pending = false);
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
          action: FilledButton(onPressed: () => context.push('/login/user'), child: const Text('Sign in')),
        ),
      );
    }
    final places = ref.watch(tripPlacesProvider).value ?? const <TripPlace>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(_slug.isEmpty ? 'New trip' : 'Finish setup'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_step > 0 && _slug.isEmpty) {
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Row(
              children: [
                for (var i = 0; i < _labels.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: ThMotion.medium,
                            curve: ThMotion.outExpo,
                            height: 4,
                            decoration: BoxDecoration(
                              color: i <= _step ? ThColors.primary : ThColors.border,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          const SizedBox(height: 6),
                          AnimatedDefaultTextStyle(
                            duration: ThMotion.medium,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: i == _step ? FontWeight.w700 : FontWeight.w500,
                              color: i == _step ? ThColors.foreground : ThColors.muted,
                            ),
                            child: Text(_labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: ThMotion.reduced(context) ? Duration.zero : ThMotion.medium,
              switchInCurve: ThMotion.outExpo,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: Offset(_forward ? 0.16 : -0.16, 0),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: ListView(
                key: ValueKey(_step),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  Text(_labels[_step], style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(_blurb, style: const TextStyle(color: ThColors.muted, height: 1.4)),
                  const SizedBox(height: 18),
                  if (_step == 0) ..._where(places),
                  if (_step == 1) ..._startChoices(),
                  if (_step == 2) ..._when(),
                  if (_step == 3)
                    _GettingThere(
                      slug: _slug,
                      start: _start,
                      onSaved: () => _next(),
                    ),
                  if (_step == 4) ..._friends(),
                ],
              ),
            ),
          ),
          if (_step != 3)
            SaveBar(
              label: _step == 4 ? 'Open the trip' : 'Continue',
              pendingLabel: 'Saving',
              pending: _pending,
              onPressed: _step == 4 ? _finish : _next,
              error: _error,
            ),
        ],
      ),
    );
  }

  String get _blurb => switch (_step) {
        0 => 'A trip is your private space. The destination decides which ready-made plans we can offer.',
        1 => 'Use a plan you already unlocked, buy one for this place, or start with an empty trip.',
        2 => 'The start date and the number of days set the trip. You can log a trip that already happened.',
        3 => 'Tell the trip how you are getting there. You can skip this and add it later.',
        _ => 'Invite up to two friends. They can edit the plan or just follow along.',
      };

  List<Widget> _where(List<TripPlace> places) {
    return [
      StepField(
        controller: _title,
        label: 'Title',
        hint: _place == null ? 'Goa with the cousins' : '${_place!.name} trip',
        autofocus: false,
        textCapitalization: TextCapitalization.sentences,
      ),
      const SizedBox(height: 12),
      _PlacePicker(
        place: _place,
        places: places,
        onChanged: (place) => setState(() {
          _place = place;
          if (_title.text.trim().isEmpty) _title.text = '${place.name} trip';
        }),
      ),
      const SizedBox(height: 12),
      StepField(
        controller: _origin,
        label: 'Starting from (optional)',
        hint: 'Bengaluru',
        autofocus: false,
        textCapitalization: TextCapitalization.words,
      ),
    ];
  }

  List<Widget> _startChoices() {
    if (_loadingPlans) return [const ThLoading(rows: 3)];
    final owned = _plans.where((item) => item.owned && !item.free).toList();
    final ready = _plans.where((item) => !item.owned || item.free).toList();
    return [
      if (_plan != null && !_scratch)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('Using ${_plan!.title}', style: const TextStyle(fontWeight: FontWeight.w700)),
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
      if (_plans.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('No ready-made plans for this destination yet.', style: TextStyle(color: ThColors.muted)),
        ),
      _ChoiceCard(
        selected: _scratch,
        icon: Icons.edit_outlined,
        title: 'Build from scratch',
        subtitle: 'An empty trip. Add days and finds as you go.',
        action: _scratch ? 'Selected' : 'Start blank',
        onTap: () => setState(() {
          _scratch = true;
          _plan = null;
        }),
      ),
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
        setState(() {
          _plan = plan;
          _scratch = false;
          if (plan.dayCount > 0) _days = plan.dayCount.clamp(1, 30);
        });
      },
    );
  }

  List<Widget> _when() {
    final start = _start;
    final end = start?.add(Duration(days: _days - 1));
    final range = start == null || end == null
        ? 'Pick a start date'
        : '${_short(start)} to ${_short(end)} · $_days days · ${_days - 1} nights';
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

String _slugify(String title) => title
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

class _PlacePicker extends StatelessWidget {
  const _PlacePicker({required this.place, required this.places, required this.onChanged});

  final TripPlace? place;
  final List<TripPlace> places;
  final ValueChanged<TripPlace> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: ThColors.border),
      ),
      title: const Text('Destination', style: TextStyle(fontSize: 12, color: ThColors.muted)),
      subtitle: Text(place == null ? 'Search a destination' : '${place!.name} · ${place!.country}', style: const TextStyle(fontSize: 16, color: ThColors.foreground)),
      trailing: const Icon(Icons.expand_more_rounded),
      onTap: () async {
        final picked = await showModalBottomSheet<TripPlace>(
          context: context,
          isScrollControlled: true,
          builder: (context) => _PlaceSheet(places: places),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class _PlaceSheet extends StatefulWidget {
  const _PlaceSheet({required this.places});

  final List<TripPlace> places;

  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final matches = widget.places.where((place) {
      if (q.isEmpty) return true;
      return place.name.toLowerCase().contains(q) || place.country.toLowerCase().contains(q);
    }).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search destinations', prefixIcon: Icon(Icons.search_rounded)),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final place = matches[index];
                  return ListTile(
                    title: Text(place.name),
                    subtitle: Text(place.country),
                    onTap: () => Navigator.pop(context, place),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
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
