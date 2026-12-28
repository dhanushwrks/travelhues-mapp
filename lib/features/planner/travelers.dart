import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../../shared/models/person.dart' show CountryItem;
import '../../shared/people_repository.dart';
import '../account/account_screen.dart' show meProvider;
import '../onboarding/onboarding_kit.dart' show showCountrySheet;
import '../onboarding/waitlist_screen.dart' show allCountriesProvider;
import 'attachments.dart' show hueField;
import 'plan_extras.dart' show showEntrySheet;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'visas.dart';

/// Me > Travellers and passports: who you travel with, and when each passport
/// runs out. Trips check these dates on their own.
class TravelersScreen extends ConsumerWidget {
  const TravelersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(travelersProvider);
    return HuePage(
      title: 'Travellers and passports',
      sub: 'Add each person once. Every trip checks their passport and visa for you.',
      back: true,
      onRefresh: () async => ref.invalidate(travelersProvider),
      children: [
        people.when(
          loading: () => const HueLoading(height: 160),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(travelersProvider),
          ),
          data: (list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (list.isEmpty)
                HueCard(
                  color: Hue.blush,
                  child: Text(
                    'Start with yourself, then the people you travel with. Children need their own passport too.',
                    style: Hue.body(14, color: Hue.rust, height: 1.45),
                  ),
                )
              else
                HueCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  child: Column(
                    children: [
                      for (final (i, t) in list.indexed) ...[
                        if (i > 0) Divider(height: 1, color: Hue.hair),
                        _TravelerRow(
                          traveler: t,
                          onTap: () => showTraveler(context, ref, traveler: t),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              HueButton(
                list.isEmpty ? 'Add yourself' : 'Add a traveller',
                icon: Icons.person_add_alt_1_rounded,
                secondary: list.isNotEmpty,
                onPressed: () => showTraveler(
                  context,
                  ref,
                  isMe: list.every((t) => !t.isMe),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'We keep names, countries and dates. Never a passport or visa number.',
                style: Hue.body(12, color: Hue.muted, height: 1.4),
              ),
            ],
          ),
        ),
        const HueSectionHeader('Visa and entry rules'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final country in entryCountries)
              HueChip(
                country,
                selected: false,
                onTap: () => showEntrySheet(context, country),
              ),
          ],
        ),
      ],
    );
  }
}

/// Countries with rules we wrote and checked.
const entryCountries = [
  'Thailand',
  'Vietnam',
  'Japan',
  'Korea',
  'Indonesia',
  'Malaysia',
  'Nepal',
  'Bhutan',
  'Maldives',
  'Mauritius',
  'Philippines',
  'Kazakhstan',
  'Fiji',
  'Macao',
  'China',
  'Georgia',
  'Armenia',
  'Azerbaijan',
  'Sri Lanka',
];

/// How a passport stands with no trip in mind.
({String text, bool warn}) passportNote(String expiry, [DateTime? today]) {
  final date = DateTime.tryParse(expiry);
  if (date == null) return (text: 'Add the expiry date', warn: true);
  final now = today ?? DateTime.now();
  final long = longDate(date);
  if (date.isBefore(DateTime(now.year, now.month, now.day))) {
    return (text: 'Expired on $long', warn: true);
  }
  // Most countries want six months left on the day of landing.
  if (date.isBefore(DateTime(now.year, now.month + 9, now.day))) {
    return (text: 'Runs out $long. Renew before your next trip', warn: true);
  }
  return (text: 'Valid until $long', warn: false);
}

class _TravelerRow extends ConsumerWidget {
  const _TravelerRow({required this.traveler, required this.onTap});
  final TravelerProfile traveler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final note = passportNote(traveler.passportExpiry);
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final now = DateTime.now();
    final active = [
      for (final v in traveler.visas)
        if (v.activeOn(now)) visaCountry(v.country, countries),
    ];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            HueAvatar(name: traveler.name, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    traveler.isMe ? '${traveler.name} (you)' : traveler.name,
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                  Text(
                    note.text,
                    style: Hue.body(
                      13,
                      color: note.warn ? Hue.orange : Hue.muted,
                    ),
                  ),
                  if (active.isNotEmpty)
                    Text(
                      '${active.length == 1 ? 'Visa' : 'Visas'}: ${active.join(', ')}',
                      style: Hue.body(13, color: Hue.green),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Hue.muted),
          ],
        ),
      ),
    );
  }
}

/// Adds or changes one traveller. Gives back their id once saved.
Future<String?> showTraveler(
  BuildContext context,
  WidgetRef ref, {
  TravelerProfile? traveler,
  bool isMe = false,
}) => showHueSheet<String>(
  context,
  title: traveler != null
      ? traveler.name
      : isMe
      ? 'Your passport'
      : 'Add a traveller',
  sub: 'Copy the date from the photo page of the passport',
  builder: (_, _) => _TravelerForm(traveler: traveler, isMe: isMe),
);

class _TravelerForm extends ConsumerStatefulWidget {
  const _TravelerForm({this.traveler, required this.isMe});
  final TravelerProfile? traveler;
  final bool isMe;

  @override
  ConsumerState<_TravelerForm> createState() => _TravelerFormState();
}

class _TravelerFormState extends ConsumerState<_TravelerForm> {
  late final _name = TextEditingController(text: widget.traveler?.name ?? '');
  late String _country = widget.traveler?.passportCountry ?? '';
  late String _expiry = widget.traveler?.passportExpiry ?? '';
  late bool _isMe = widget.traveler?.isMe ?? widget.isMe;
  late var _visas = [...?widget.traveler?.visas];
  bool _busy = false;
  String _error = '';
  bool _filled = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Add a name');
      return;
    }
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      final country = _country.isEmpty ? 'IN' : _country;
      if (_isMe &&
          ref.read(meProvider).value?.country.toUpperCase() != country) {
        // Visa rules follow your own passport. First, so trying again after a
        // failure never adds the same person twice.
        await ref.read(peopleRepositoryProvider).updateMe({'country': country});
        ref.invalidate(meProvider);
        ref.invalidate(entryProvider);
      }
      final id = await ref
          .read(plannerRepositoryProvider)
          .saveTraveler(
            TravelerProfile(
              id: widget.traveler?.id ?? '',
              name: _name.text.trim(),
              passportCountry: country,
              passportExpiry: _expiry,
              isMe: _isMe,
              visas: _visas,
            ),
          );
      ref.invalidate(travelersProvider);
      ref.invalidate(planProvider);
      navigator.pop(id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = hueError(e);
      });
    }
  }

  Future<void> _visa(List<CountryItem> countries, [HeldVisa? old]) async {
    final visa = await showVisa(context, countries: countries, visa: old);
    if (visa == null || !mounted) return;
    setState(
      () => _visas = [
        for (final v in _visas)
          if (v != old) v,
        visa,
      ],
    );
  }

  Future<void> _delete() async {
    final traveler = widget.traveler!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${traveler.name}?'),
        content: const Text(
          'Their passport date and visas are deleted, and your trips stop checking them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await ref.read(plannerRepositoryProvider).removeTraveler(traveler.id);
      ref.invalidate(travelersProvider);
      ref.invalidate(planProvider);
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = hueError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider).value;
    if (!_filled && me != null) {
      _filled = true;
      if (_country.isEmpty) _country = me.country.toUpperCase();
      if (_isMe && widget.traveler == null && _name.text.isEmpty) {
        _name.text = me.displayName;
      }
    }
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final code = _country.isEmpty ? 'IN' : _country;
    final country = countries
        .where((c) => c.code.toUpperCase() == code)
        .firstOrNull;
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          style: Hue.body(15),
          decoration: hueField('First name is enough'),
        ),
        const SizedBox(height: 6),
        HueField(
          icon: Icons.badge_outlined,
          label: 'Passport from',
          value: country?.name ?? (code == 'IN' ? 'India' : code),
          onTap: () async {
            final picked = await showCountrySheet(
              context,
              countries: countries,
              selected: {code},
              multi: false,
            );
            final next = picked?.firstOrNull ?? '';
            if (next.isNotEmpty) setState(() => _country = next.toUpperCase());
          },
        ),
        const SizedBox(height: 10),
        HueField(
          icon: Icons.event_available_rounded,
          label: 'Passport expiry date',
          value: switch (DateTime.tryParse(_expiry)) {
            final date? => longDate(date),
            _ => '',
          },
          placeholder: 'Add the date',
          onTap: () async {
            final picked = await showHueFarDate(
              context,
              title: 'Passport expiry date',
              value:
                  DateTime.tryParse(_expiry) ??
                  DateTime(now.year + 5, now.month, 1),
              firstYear: now.year - 1,
              lastYear: now.year + 15,
            );
            if (picked != null) {
              setState(() => _expiry = ymd(picked));
            }
          },
        ),
        const SizedBox(height: 16),
        Text(
          _isMe ? 'YOUR VISAS' : 'VISAS THEY HOLD',
          style: Hue.label(),
        ),
        const SizedBox(height: 6),
        for (final v in _visas)
          VisaRow(
            visa: v,
            countries: countries,
            onTap: () => _visa(countries, v),
            onRemove: () => setState(() => _visas = [..._visas]..remove(v)),
          ),
        HueButton(
          'Add a visa',
          icon: Icons.add_rounded,
          secondary: true,
          onPressed: () => _visa(countries),
        ),
        const SizedBox(height: 6),
        HueSwitchRow(
          title: 'This is me',
          sub: 'Your visa rules follow this passport',
          value: _isMe,
          onChanged: (v) => setState(() => _isMe = v),
        ),
        const SizedBox(height: 14),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
        HueButton('Save', busy: _busy, onPressed: _save),
        if (widget.traveler != null)
          TextButton(
            onPressed: _busy ? null : _delete,
            child: Text(
              'Remove this traveller',
              style: Hue.body(13, weight: FontWeight.w600, color: Hue.warn),
            ),
          ),
      ],
    );
  }
}
