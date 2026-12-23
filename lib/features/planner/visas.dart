import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../../shared/models/person.dart' show CountryItem;
import '../account/account_kit.dart' show HueProblem;
import '../onboarding/onboarding_kit.dart' show showCountrySheet;
import '../onboarding/waitlist_screen.dart' show allCountriesProvider;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travelers.dart' show showTraveler;

/// One visa for many countries: held under one name.
const _schengen = 'EU';

String visaCountry(String code, List<CountryItem> countries) => code == _schengen
    ? 'Schengen area'
    : countries.where((c) => c.code.toUpperCase() == code).firstOrNull?.name ??
          code;

/// How a visa stands with no trip in mind.
({String text, bool warn}) visaNote(HeldVisa visa, [DateTime? today]) {
  final now = today ?? DateTime.now();
  final until = DateTime.tryParse(visa.until);
  final from = DateTime.tryParse(visa.from);
  final date = until == null ? visa.until : longDate(until);
  if (!visa.activeOn(now)) return (text: 'Ended $date', warn: true);
  final entries = visa.many ? 'many entries' : 'one entry';
  if (from != null && from.isAfter(now)) {
    return (text: '${longDate(from)} to $date, $entries', warn: false);
  }
  return (text: 'Valid until $date, $entries', warn: false);
}

class VisaRow extends StatelessWidget {
  const VisaRow({
    super.key,
    required this.visa,
    required this.countries,
    required this.onTap,
    required this.onRemove,
  });
  final HeldVisa visa;
  final List<CountryItem> countries;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final name = visaCountry(visa.country, countries);
    final note = visaNote(visa);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HueCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              note.warn ? Icons.event_busy_rounded : Icons.verified_outlined,
              size: 22,
              color: note.warn ? Hue.orange : Hue.green,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: Hue.body(15, weight: FontWeight.w700)),
                  Text(
                    note.text,
                    style: Hue.body(
                      13,
                      color: note.warn ? Hue.orange : Hue.muted,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove the $name visa',
              icon: const Icon(Icons.close_rounded, size: 20, color: Hue.muted),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}

/// Adds or changes one visa. Null when they went back.
Future<HeldVisa?> showVisa(
  BuildContext context, {
  required List<CountryItem> countries,
  HeldVisa? visa,
  String country = '',
}) => showHueSheet<HeldVisa>(
  context,
  title: visa == null ? 'Add a visa' : 'Change the visa',
  sub: 'Copy the dates from the visa. We never ask for its number.',
  builder: (_, _) =>
      _VisaForm(countries: countries, visa: visa, country: country),
);

class _VisaForm extends StatefulWidget {
  const _VisaForm({required this.countries, this.visa, required this.country});
  final List<CountryItem> countries;
  final HeldVisa? visa;
  final String country;

  @override
  State<_VisaForm> createState() => _VisaFormState();
}

class _VisaFormState extends State<_VisaForm> {
  late String _country = widget.visa?.country ?? widget.country;
  late String _from = widget.visa?.from ?? '';
  late String _until = widget.visa?.until ?? '';
  late bool _many = widget.visa?.many ?? false;
  String _error = '';

  Future<void> _pickCountry() async {
    final picked = await showCountrySheet(
      context,
      countries: [
        const CountryItem(code: _schengen, name: 'Schengen area', flag: '🇪🇺'),
        ...widget.countries,
      ],
      selected: {_country},
      multi: false,
    );
    final code = picked?.firstOrNull ?? '';
    if (code.isNotEmpty) setState(() => _country = code.toUpperCase());
  }

  Future<String> _date(String title, String value) async {
    final now = DateTime.now();
    final picked = await showHueFarDate(
      context,
      title: title,
      value: DateTime.tryParse(value) ?? now,
      firstYear: now.year - 10,
      lastYear: now.year + 10,
    );
    return picked == null ? value : ymd(picked);
  }

  void _save() {
    final error = _country.isEmpty
        ? 'Pick the country'
        : _until.isEmpty
        ? 'Add the last day on the visa'
        : _from.isNotEmpty && _from.compareTo(_until) > 0
        ? 'The visa ends before it starts. Check the dates.'
        : '';
    if (error.isNotEmpty) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(
      HeldVisa(country: _country, from: _from, until: _until, many: _many),
    );
  }

  String _shown(String value) => switch (DateTime.tryParse(value)) {
    final date? => longDate(date),
    _ => '',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueField(
        icon: Icons.public_rounded,
        label: 'Visa for',
        value: _country.isEmpty ? '' : visaCountry(_country, widget.countries),
        placeholder: 'Pick the country',
        onTap: _pickCountry,
      ),
      const SizedBox(height: 10),
      HueSegment(
        options: const ['One entry', 'Many entries'],
        value: _many ? 'Many entries' : 'One entry',
        onChanged: (v) => setState(() => _many = v == 'Many entries'),
      ),
      const SizedBox(height: 10),
      HueField(
        icon: Icons.event_available_rounded,
        label: 'Valid until',
        value: _shown(_until),
        placeholder: 'Add the date',
        onTap: () async {
          final next = await _date('Valid until', _until);
          if (mounted) setState(() => _until = next);
        },
      ),
      const SizedBox(height: 10),
      HueField(
        icon: Icons.event_rounded,
        label: 'Valid from, if it says so',
        value: _shown(_from),
        placeholder: 'Add the date',
        onTap: () async {
          final next = await _date('Valid from', _from);
          if (mounted) setState(() => _from = next);
        },
      ),
      const SizedBox(height: 16),
      HueProblem(_error),
      HueButton(
        widget.visa == null ? 'Add the visa' : 'Done',
        onPressed: _save,
      ),
    ],
  );
}

/// On the visa line of a trip: who holds one already.
class TripVisaList extends ConsumerStatefulWidget {
  const TripVisaList({super.key, required this.visas});
  final TripVisas visas;

  @override
  ConsumerState<TripVisaList> createState() => _TripVisaListState();
}

class _TripVisaListState extends ConsumerState<TripVisaList> {
  bool _busy = false;
  String _error = '';

  /// The visa of one of the traveler's own people, straight to its dates.
  Future<void> _add(TravelerProfile t) async {
    final code = widget.visas.country;
    final old = t.visas.where((v) => v.country == code).firstOrNull;
    final visa = await showVisa(
      context,
      countries: ref.read(allCountriesProvider).value ?? const [],
      visa: old,
      country: code,
    );
    if (visa == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref
          .read(plannerRepositoryProvider)
          .saveTraveler(
            t.withVisas([
              for (final v in t.visas)
                if (v != old) v,
              visa,
            ]),
          );
      ref.invalidate(travelersProvider);
      ref.invalidate(planProvider);
    } catch (e) {
      _error = hueError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(travelersProvider).value ?? const <TravelerProfile>[];
    final lines = widget.visas.lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('ALREADY HAVE A VISA?', style: Hue.label()),
        const SizedBox(height: 4),
        Text(
          'Add its dates and we check them against this trip.',
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
        const SizedBox(height: 8),
        if (lines.isEmpty)
          HueButton(
            'Add yourself and your visa',
            icon: Icons.add_rounded,
            secondary: true,
            onPressed: () => showTraveler(context, ref, isMe: true),
          )
        else
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                for (final (i, line) in lines.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: Hue.hair),
                  _row(line, own.where((t) => t.id == line.id).firstOrNull),
                ],
              ],
            ),
          ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
      ],
    );
  }

  Widget _row(PassportLine line, TravelerProfile? own) {
    final date = DateTime.tryParse(line.expiry);
    final until = date == null ? '' : ' until ${longDate(date)}';
    final (text, color) = switch (line.state) {
      'ok' => ('Visa fine for this trip$until', Hue.green),
      'short' => ('Visa$until does not cover every day', Hue.orange),
      _ => ('No visa saved', Hue.muted),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: HueAvatar(name: line.name, size: 38),
      title: Text(line.name, style: Hue.body(15, weight: FontWeight.w700)),
      subtitle: Text(text, style: Hue.body(13, color: color)),
      trailing: own == null
          ? null
          : _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: Hue.ink2),
            )
          : Text(
              line.state == 'none' ? 'Add' : 'Change',
              style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
            ),
      onTap: own == null || _busy ? null : () => _add(own),
    );
  }
}
