import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../account/account_kit.dart';
import '../account/account_screen.dart';
import '../account/travel_picks.dart';
import '../creators/creator_profile_screen.dart';
import '../creators/promo_shelf.dart';
import '../onboarding/onboarding_kit.dart';
import 'promo_group_card.dart';
import 'service_forms.dart';
import 'studio_api.dart';

/// `/creator/setup`: the guided setup after a creator account is made.
///
/// Each step saves on its own, so leaving half-way loses nothing and coming
/// back opens the first step that is not done. Every step can be skipped.
class CreatorSetupScreen extends ConsumerStatefulWidget {
  const CreatorSetupScreen({super.key, this.start = ''});

  /// Step key to open, or empty for the first one not done.
  final String start;

  @override
  ConsumerState<CreatorSetupScreen> createState() => _CreatorSetupScreenState();
}

class _CreatorSetupScreenState extends ConsumerState<CreatorSetupScreen> {
  Object? _error;
  bool _busy = false;
  String _step = '';

  Json _setup = {};
  Person? _me;
  ServicesDraft? _services;
  HoursDraft? _hours;
  List<Json> _serviceRows = const [];
  Json _hoursRow = {};
  final _headline = TextEditingController();
  final _bio = TextEditingController();
  String _avatar = '';

  StudioApi get _api => ref.read(studioApiProvider);

  List<String> get _steps => [
    'page',
    'services',
    if (_services?.callsOn ?? false) 'hours',
    'promo',
    'trip',
    'live',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _headline.dispose();
    _bio.dispose();
    _services?.dispose();
    _hours?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final (setup, services, hours, me) = await (
        _api.setup(),
        _api.services(),
        _api.availability(),
        // Not `meProvider.future`: that retries quietly and may never finish.
        ref.read(contentRepositoryProvider).loadMe(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _setup = setup;
        _me = me;
        _headline.text = me?.headline ?? '';
        _bio.text = me?.bio ?? '';
        _serviceRows = services;
        _hoursRow = hours;
        _services = ServicesDraft(services, suggestDm: true);
        _hours = HoursDraft(hours, suggest: true);
        final open = setup.l('steps').where((s) => !s.b('done')).firstOrNull;
        _step = _steps.contains(widget.start)
            ? widget.start
            : open?.s('key') ?? 'live';
        if (_step == 'live') _discard();
      });
    } on ParallelWaitError catch (e) {
      final dynamic errors = e.errors;
      final first = errors.$1 ?? errors.$2 ?? errors.$3 ?? errors.$4;
      if (mounted) setState(() => _error = first?.error ?? e);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _go(int by) {
    final steps = _steps;
    final next = steps.indexOf(_step) + by;
    if (next < 0) return _leave();
    if (next < steps.length) setState(() => _step = steps[next]);
  }

  /// Back to what is saved, so suggestions nobody confirmed do not show up in
  /// the summary as if they were set.
  void _discard() {
    final (services, hours) = (_services, _hours);
    _services = ServicesDraft(_serviceRows);
    _hours = HoursDraft(_hoursRow);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      services?.dispose();
      hours?.dispose();
    });
  }

  void _skip() {
    if (_step == 'services' || _step == 'hours') _discard();
    _go(1);
  }

  void _leave() {
    ref.invalidate(studioSetupProvider);
    ref.invalidate(studioSummaryProvider);
    context.go('/storefront');
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continue() async {
    FocusScope.of(context).unfocus();
    switch (_step) {
      case 'page':
        final bio = _bio.text.trim();
        if (bio.isNotEmpty && bio.length < 20) {
          return hueToast(context, 'Write at least a sentence about you');
        }
        await _run(() async {
          final patch = {
            if (_avatar.isNotEmpty) 'avatarDataUrl': _avatar,
            if (_headline.text.trim() != (_me?.headline ?? ''))
              'headline': _headline.text.trim(),
            if (bio.isNotEmpty && bio != (_me?.bio ?? '')) 'bio': bio,
          };
          if (patch.isNotEmpty) {
            _me = await ref.read(peopleRepositoryProvider).updateMe(patch);
            _avatar = '';
            ref.invalidate(meProvider);
            ref.invalidate(profileProvider);
          }
          _go(1);
        });
      case 'services':
        final d = _services!;
        if (d.problem.isNotEmpty) return hueToast(context, d.problem);
        await _run(() async {
          if (d.changed) {
            await d.save(_api);
            _serviceRows = await _api.services();
            _services = ServicesDraft(_serviceRows);
            WidgetsBinding.instance.addPostFrameCallback((_) => d.dispose());
          }
          ref.invalidate(studioServicesProvider);
          _go(1);
        });
      case 'hours':
        final d = _hours!;
        if (d.isEmpty) return hueToast(context, 'Pick at least one day');
        if (d.problem.isNotEmpty) return hueToast(context, d.problem);
        await _run(() async {
          if (d.changed) {
            _hoursRow = await d.save(_api);
            _hours = HoursDraft(_hoursRow);
            WidgetsBinding.instance.addPostFrameCallback((_) => d.dispose());
          }
          ref.invalidate(studioHoursProvider);
          _go(1);
        });
      case 'live':
        await _run(() async {
          await _api.patchSettings({
            'onboardingStep': 'done',
            if (_services!.anyOn) 'status': 'live',
          });
          if (!mounted) return;
          hueToast(
            context,
            _services!.anyOn ? 'You are live' : 'Your page is ready',
          );
          _leave();
        });
      default:
        _go(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return HuePage(
        back: true,
        onBack: _leave,
        title: 'Set up your page',
        children: [HueError(error: _error!, onRetry: _load)],
      );
    }
    if (_step.isEmpty) {
      return HuePage(
        back: true,
        onBack: _leave,
        title: 'Set up your page',
        children: const [HueLoading(height: 320)],
      );
    }
    final steps = _steps;
    final at = steps.indexOf(_step);
    final (title, sub, body, label) = switch (_step) {
      'page' => (
        'Show who you are',
        'A face and two lines. Travellers trust pages with a photo.',
        _page(),
        'Continue',
      ),
      'services' => (
        'What can people book?',
        'We picked prices to start with. Change anything, any time.',
        <Widget>[
          ServicesForm(
            draft: _services!,
            feePercent: _setup.d('platformFeePercent'),
          ),
        ],
        'Continue',
      ),
      'hours' => (
        'When do you take calls?',
        'Travellers only see times inside these hours.',
        <Widget>[HoursForm(draft: _hours!)],
        'Continue',
      ),
      'promo' => (
        'Share things you use',
        'Put products in a group, with your own affiliate links. The shop pays you when someone buys.',
        _promo(),
        'Continue',
      ),
      'trip' => (
        'Add your first trip',
        'A day-by-day plan people can follow, free or paid.',
        _trip(),
        'Continue',
      ),
      _ => (
        'Ready to open',
        'This is what travellers will find on your page.',
        _live(),
        _services!.anyOn ? 'Go live' : 'Finish',
      ),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _go(-1);
      },
      child: HuePage(
        // A new key per step starts each one at the top.
        key: ValueKey(_step),
        back: true,
        onBack: () => _go(-1),
        title: title,
        sub: sub,
        actions: [
          TextButton(
            onPressed: _busy ? null : _leave,
            child: Text(
              'Finish later',
              style: Hue.body(13, weight: FontWeight.w600, color: Hue.ink2),
            ),
          ),
        ],
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HueButton(label, busy: _busy, onPressed: _continue),
            // Always two rows: otherwise "Go live" would land where "Skip for
            // now" was, and a quick second tap would open the page.
            if (_step != 'live' || _services!.anyOn)
              TextButton(
                onPressed: _busy
                    ? null
                    : _step == 'live'
                    ? _leave
                    : _skip,
                child: Text(
                  _step == 'live' ? 'Not yet' : 'Skip for now',
                  style: Hue.body(13, weight: FontWeight.w600, color: Hue.ink2),
                ),
              ),
          ],
        ),
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HueProgress((at + 1) / steps.length),
              const SizedBox(height: 6),
              Text(
                'Step ${at + 1} of ${steps.length}',
                style: Hue.body(12, color: Hue.muted),
              ),
            ],
          ),
          ...body,
        ],
      ),
    );
  }

  /// What a sheet saved by itself. The words typed here stay.
  Future<void> _told(Future<bool> saved) async {
    if (!await saved || !mounted) return;
    try {
      final me = await ref.read(contentRepositoryProvider).loadMe();
      if (mounted && me != null) setState(() => _me = me);
    } catch (_) {
      // Saved all the same; the row says so next time.
    }
  }

  List<Widget> _page() => [
    PhotoPickerTile(
      label: 'Your photo',
      round: true,
      dataUrl: _avatar,
      existingUrl: mediaUrl(_me?.avatarUrl ?? ''),
      onChanged: (v) => setState(() => _avatar = v),
    ),
    TextField(
      controller: _headline,
      maxLength: 80,
      textCapitalization: TextCapitalization.sentences,
      style: Hue.body(15),
      decoration: hueInput(
        'Island hopping on a small budget',
        label: 'One line about you',
      ),
    ),
    TextField(
      controller: _bio,
      maxLength: 600,
      minLines: 3,
      maxLines: 6,
      textCapitalization: TextCapitalization.sentences,
      style: Hue.body(15),
      decoration: hueInput(
        'Where you go, and what you can help with',
        label: 'About you',
      ),
    ),
    if (_me case final me?)
      HueGroup(
        title: 'On your page',
        children: [
          HueRow(
            icon: Icons.flag_outlined,
            title: 'Countries you have been to',
            value: me.countriesTraveled.isEmpty
                ? 'Add'
                : '${me.countriesTraveled.length}',
            onTap: () => _told(pickVisited(context, ref, me)),
          ),
          HueRow(
            icon: Icons.favorite_border_rounded,
            title: 'How you explore',
            value: me.hobbies.isEmpty ? 'Add' : me.hobbies.join(', '),
            onTap: () => _told(pickInterests(context, me)),
          ),
        ],
      ),
    Text(
      'Cover picture, intro video and more links are in Edit profile.',
      style: Hue.body(12, color: Hue.muted),
    ),
  ];

  List<Widget> _promo() {
    final list =
        ref.watch(studioProductsProvider).asData?.value ?? const <Json>[];
    return [
      for (final (name, items) in promoGroups(list))
        if (name.isNotEmpty)
          PromoGroupCard(name: name, items: items)
        else
          for (final p in items) PromoGroupCard(name: '', items: [p]),
      HueButton(
        list.isEmpty ? 'Make your first group' : 'Add another group',
        secondary: true,
        icon: Icons.add_rounded,
        onPressed: () => context.push('/creator/promo'),
      ),
      HueCard(
        color: Hue.mint,
        child: Text(
          'Good first groups: "My beach bag" with sunscreen and a dry bag, or "What I film with". Travellers see an "Affiliate link" note next to each product.',
          style: Hue.body(13, color: Hue.green),
        ),
      ),
    ];
  }

  List<Widget> _trip() {
    final trips =
        ref.watch(studioTripsProvider).asData?.value ?? const <Json>[];
    return [
      for (final t in trips)
        HueCard(
          onTap: () => _openTrip('/creator/trips/${t.s('id')}'),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: StockArt(t.s('cover')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t.s('title'),
                  style: Hue.body(14, weight: FontWeight.w700),
                ),
              ),
              HueBadge(
                t.s('status') == 'live' ? 'On your page' : 'Draft',
                bg: t.s('status') == 'live' ? Hue.mint : Hue.hair,
              ),
            ],
          ),
        ),
      HueButton(
        trips.isEmpty ? 'Build a trip' : 'Build another',
        secondary: true,
        icon: Icons.route_rounded,
        onPressed: () => _openTrip('/creator/build'),
      ),
      Text(
        'Answer a few questions, then fill the days in the same planner travellers use. Niya can write a first version. It stays a draft until you publish.',
        style: Hue.body(13, color: Hue.muted),
      ),
    ];
  }

  Future<void> _openTrip(String path) async {
    await context.push(path);
    ref.invalidate(studioTripsProvider);
  }

  List<Widget> _live() {
    final username = ref.read(sessionProvider).value?.username ?? '';
    final on = _services!.rows.where((r) => r.enabled).toList();
    final products =
        ref.watch(studioProductsProvider).asData?.value ?? const <Json>[];
    final promo = products.length;
    final groups = promoGroups(products).where((g) => g.$1.isNotEmpty).length;
    final trips =
        ref
            .watch(studioTripsProvider)
            .asData
            ?.value
            .where((t) => t.s('status') == 'live')
            .length ??
        0;
    final hasPage =
        (_me?.avatarUrl ?? '').isNotEmpty && (_me?.bio ?? '').length >= 20;
    final rows = [
      (
        step: 'page',
        ok: hasPage,
        text: hasPage ? 'Photo and bio' : 'No photo or bio yet',
      ),
      for (final r in on)
        (
          step: 'services',
          ok: true,
          text:
              '${serviceName(r.kind)}, ${formatInr(r.rupees)}'
              '${r.kind == 'call' ? ' for ${r.minutes} min' : ', ${withinLabel(r.hours)}'}',
        ),
      if (on.isEmpty)
        (step: 'services', ok: false, text: 'Nothing to book yet'),
      if (_services!.callsOn && _hours!.isEmpty)
        (step: 'hours', ok: false, text: 'No call hours yet'),
      (
        step: 'promo',
        ok: promo > 0,
        text: promo == 0
            ? 'No products yet'
            : '$promo ${promo == 1 ? 'product' : 'products'}'
                  '${groups == 0
                      ? ''
                      : groups == 1
                      ? ' in 1 group'
                      : ' in $groups groups'}',
      ),
      (
        step: 'trip',
        ok: trips > 0,
        text: trips == 0
            ? 'No trips yet'
            : '$trips ${trips == 1 ? 'trip' : 'trips'}',
      ),
    ];
    return [
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          children: [
            for (final r in rows)
              ListTile(
                leading: HueTick(
                  done: r.ok,
                  off: Icons.radio_button_unchecked_rounded,
                  color: Hue.green,
                  offColor: Hue.faint,
                ),
                title: Text(
                  r.text,
                  style: Hue.body(14, color: r.ok ? Hue.ink : Hue.muted),
                ),
                trailing: Text(
                  r.ok ? 'Edit' : 'Add',
                  style: Hue.body(
                    13,
                    weight: FontWeight.w700,
                    color: Hue.green,
                  ),
                ),
                onTap: () => setState(() => _step = r.step),
              ),
          ],
        ),
      ),
      if (on.isNotEmpty && !_setup.b('paymentsOpen'))
        HueCard(
          color: Hue.blush,
          child: Text(
            'Payments are not open yet. Travellers will see your prices now, and can book as soon as payments start.',
            style: Hue.body(13, color: Hue.rust),
          ),
        ),
      HueButton(
        'See your page',
        secondary: true,
        icon: Icons.visibility_outlined,
        onPressed: username.isEmpty ? null : () => context.push('/u/$username'),
      ),
    ];
  }
}
