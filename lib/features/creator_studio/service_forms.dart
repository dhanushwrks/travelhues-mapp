import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import 'studio_api.dart';

/// Names and one-liners for the four things a creator can sell, in the order
/// they are offered.
const serviceInfo = {
  'dm': (
    icon: Icons.forum_outlined,
    name: 'Priority DM',
    sub: 'They ask one question, you answer by chat',
  ),
  'call': (
    icon: Icons.videocam_outlined,
    name: '1:1 video call',
    sub: 'They pick a time from your hours',
  ),
  'custom_plan': (
    icon: Icons.route_outlined,
    name: 'Custom itinerary',
    sub: 'You build a trip just for them',
  ),
  'plan_review': (
    icon: Icons.fact_check_outlined,
    name: 'Plan review',
    sub: 'You check a plan they already made',
  ),
};

String serviceName(String kind) =>
    serviceInfo[kind]?.name ?? (kind == 'content' ? 'Plan' : kind);

/// "within 24 hours", "within 5 days".
String withinLabel(int hours) => hours <= 0
    ? ''
    : hours < 48
    ? 'within $hours hours'
    : 'within ${(hours / 24).round()} days';

/// How long a creator has to say yes to a request: "within 24 hours".
String acceptLabel(Json service) =>
    withinLabel(service.i('acceptHours') > 0 ? service.i('acceptHours') : 24);

InputDecoration hueInput(String hint, {String? prefix, String? label}) =>
    InputDecoration(
      hintText: hint,
      labelText: label,
      prefixText: prefix,
      filled: true,
      fillColor: Hue.white,
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Hue.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Hue.line),
      ),
    );

// ───────────────────────────── Services ─────────────────────────────

class ServiceDraft {
  ServiceDraft(Json row, {bool? enabled})
    : kind = row.s('kind'),
      enabled = enabled ?? row.b('enabled'),
      _savedEnabled = row.b('enabled'),
      price = TextEditingController(text: row.d('priceInr').round().toString()),
      minutes = row.i('durationMin'),
      hours = row.i('slaHours'),
      low = row.m('suggestion').d('lowInr'),
      high = row.m('suggestion').d('highInr') {
    _saved = _shape;
  }

  final String kind;
  bool enabled;
  final bool _savedEnabled;
  final TextEditingController price;
  int minutes;
  int hours;
  final double low;
  final double high;
  late final String _saved;

  int get rupees => int.tryParse(price.text.trim()) ?? 0;
  String get _shape => '$rupees $minutes $hours';
  bool get changed => enabled != _savedEnabled || _shape != _saved;

  Json get body => {
    'enabled': enabled,
    // A half-typed price on a switched-off service is not worth an error.
    if (enabled) ...{
      'priceInr': rupees,
      if (kind == 'call') 'durationMin': minutes else 'slaHours': hours,
    },
  };
}

/// Edits to the four services, saved together.
class ServicesDraft extends ChangeNotifier {
  /// [suggestDm] switches Priority DM on for a creator who has set nothing up:
  /// it needs no calendar, so it is the easiest first thing to offer.
  ServicesDraft(List<Json> rows, {bool suggestDm = false})
    : rows = [
        for (final row in rows)
          ServiceDraft(
            row,
            enabled:
                suggestDm &&
                    row.s('kind') == 'dm' &&
                    !rows.any((r) => r.b('configured'))
                ? true
                : null,
          ),
      ];

  final List<ServiceDraft> rows;

  void edit(VoidCallback change) {
    change();
    notifyListeners();
  }

  bool get changed => rows.any((r) => r.changed);
  bool get callsOn => rows.any((r) => r.kind == 'call' && r.enabled);
  bool get anyOn => rows.any((r) => r.enabled);

  String get problem {
    for (final r in rows) {
      if (r.enabled && r.rupees < 49) {
        return '${serviceName(r.kind)}: set a price of at least ₹49';
      }
      if (r.enabled && r.rupees > 100000) {
        return '${serviceName(r.kind)}: the most you can charge is ₹1,00,000';
      }
    }
    return '';
  }

  Future<void> save(StudioApi api) async {
    for (final r in rows.where((r) => r.changed)) {
      await api.putService(r.kind, r.body);
    }
  }

  @override
  void dispose() {
    for (final r in rows) {
      r.price.dispose();
    }
    super.dispose();
  }
}

class ServicesForm extends StatelessWidget {
  const ServicesForm({
    super.key,
    required this.draft,
    required this.feePercent,
  });
  final ServicesDraft draft;
  final double feePercent;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in draft.rows) ...[
          _card(context, r),
          const SizedBox(height: 12),
        ],
      ],
    ),
  );

  Widget _card(BuildContext context, ServiceDraft r) {
    final info = serviceInfo[r.kind]!;
    final youGet = r.rupees * (1 - feePercent / 100);
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(info.icon, color: Hue.link),
              const SizedBox(width: 12),
              Expanded(
                child: HueSwitchRow(
                  title: info.name,
                  sub: info.sub,
                  value: r.enabled,
                  onChanged: (v) => draft.edit(() => r.enabled = v),
                ),
              ),
            ],
          ),
          if (r.enabled) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 132,
                  child: TextField(
                    key: ValueKey('price-${r.kind}'),
                    controller: r.price,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => draft.edit(() {}),
                    style: Hue.body(18, weight: FontWeight.w700),
                    decoration: hueInput('0', prefix: '₹ ', label: 'Price'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'You get ${formatInr(youGet)}',
                        style: Hue.body(14, weight: FontWeight.w700),
                      ),
                      Text(
                        'after the ${feePercent.toStringAsFixed(feePercent % 1 == 0 ? 0 : 1)}% fee'
                        '${r.high > 0 ? '. Suggested ${formatInr(r.low)} to ${formatInr(r.high)}' : ''}',
                        style: Hue.body(12, color: Hue.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              r.kind == 'call'
                  ? 'CALL LENGTH'
                  : r.kind == 'dm'
                  ? 'YOU REPLY WITHIN'
                  : 'ONCE YOU ACCEPT, YOU DELIVER WITHIN',
              style: Hue.label(),
            ),
            const SizedBox(height: 8),
            if (r.kind == 'call')
              _choice(
                const [15, 30, 45, 60],
                r.minutes,
                (v) => '$v min',
                (v) => draft.edit(() => r.minutes = v),
              )
            else
              _choice(
                r.kind == 'dm' ? const [12, 24, 48] : const [48, 72, 120, 168],
                r.hours,
                (v) => v < 48 ? '$v hours' : '${(v / 24).round()} days',
                (v) => draft.edit(() => r.hours = v),
              ),
          ],
        ],
      ),
    );
  }

  /// Chips; a value set elsewhere that is not in the list still shows.
  Widget _choice(
    List<int> options,
    int value,
    String Function(int) label,
    ValueChanged<int> onTap,
  ) {
    final all = {...options, if (value > 0) value}.toList()..sort();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in all)
          HueChip(label(v), selected: v == value, onTap: () => onTap(v)),
      ],
    );
  }
}

// ───────────────────────────── Call hours ─────────────────────────────

const _days = {
  'mon': 'Monday',
  'tue': 'Tuesday',
  'wed': 'Wednesday',
  'thu': 'Thursday',
  'fri': 'Friday',
  'sat': 'Saturday',
  'sun': 'Sunday',
};

typedef HourWindow = ({String start, String end});

const _presets = <String, Map<String, HourWindow>>{
  'Weekday evenings': {
    'mon': (start: '18:00', end: '21:00'),
    'tue': (start: '18:00', end: '21:00'),
    'wed': (start: '18:00', end: '21:00'),
    'thu': (start: '18:00', end: '21:00'),
    'fri': (start: '18:00', end: '21:00'),
  },
  'Weekends': {
    'sat': (start: '10:00', end: '17:00'),
    'sun': (start: '10:00', end: '17:00'),
  },
  'Weekday daytime': {
    'mon': (start: '10:00', end: '17:00'),
    'tue': (start: '10:00', end: '17:00'),
    'wed': (start: '10:00', end: '17:00'),
    'thu': (start: '10:00', end: '17:00'),
    'fri': (start: '10:00', end: '17:00'),
  },
};

/// Time zones offered by name; anything already saved is kept as it is.
const _zones = {
  'Asia/Kolkata': 'India',
  'Asia/Bangkok': 'Thailand',
  'Asia/Dubai': 'Dubai',
  'Asia/Singapore': 'Singapore',
  'Europe/London': 'UK',
  'America/New_York': 'US East',
};

String clockLabel(String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts.first) ?? 0;
  final m = parts.length > 1 ? parts[1] : '00';
  final hour = h % 12 == 0 ? 12 : h % 12;
  return '$hour${m == '00' ? '' : ':$m'} ${h < 12 ? 'AM' : 'PM'}';
}

int _minutes(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// Weekly hours a creator takes calls.
class HoursDraft extends ChangeNotifier {
  HoursDraft(Json row, {bool suggest = false})
    : timezone = row.s('timezone').isEmpty ? 'Asia/Kolkata' : row.s('timezone'),
      maxPerDay = row.i('maxPerDay'),
      weekly = {
        for (final e in row.m('weekly').entries)
          if (e.value is List)
            e.key: [
              for (final w in (e.value as List).whereType<Map>())
                (start: '${w['start']}', end: '${w['end']}'),
            ],
      } {
    _saved = _shape;
    if (suggest && isEmpty) _fill(_presets['Weekday evenings']!);
  }

  String timezone;

  /// 0 means no daily limit.
  int maxPerDay;
  Map<String, List<HourWindow>> weekly;
  late final String _saved;

  String get _shape =>
      '$timezone $maxPerDay ${[for (final d in _days.keys) weekly[d] ?? const []]}';
  bool get changed => _shape != _saved;
  bool get isEmpty => weekly.values.every((w) => w.isEmpty);

  void _fill(Map<String, HourWindow> preset) => weekly = {
    for (final e in preset.entries) e.key: [e.value],
  };

  bool matches(String preset) {
    final want = _presets[preset]!;
    return _days.keys.every((d) {
      final have = weekly[d] ?? const <HourWindow>[];
      final w = want[d];
      return w == null ? have.isEmpty : have.length == 1 && have.first == w;
    });
  }

  void usePreset(String name) => edit(() => _fill(_presets[name]!));

  void edit(VoidCallback change) {
    change();
    notifyListeners();
  }

  String get problem {
    for (final e in weekly.entries) {
      final list = [...e.value]
        ..sort((a, b) => _minutes(a.start).compareTo(_minutes(b.start)));
      for (var i = 0; i < list.length; i++) {
        if (_minutes(list[i].end) <= _minutes(list[i].start)) {
          return '${_days[e.key]}: the end has to be after the start';
        }
        if (i > 0 && _minutes(list[i].start) < _minutes(list[i - 1].end)) {
          return '${_days[e.key]}: two times overlap';
        }
      }
    }
    return '';
  }

  Future<Json> save(StudioApi api) => api.putAvailability({
    'timezone': timezone,
    'maxPerDay': maxPerDay == 0 ? null : maxPerDay,
    'weekly': {
      for (final e in weekly.entries)
        if (e.value.isNotEmpty)
          e.key: [
            for (final w in e.value) {'start': w.start, 'end': w.end},
          ],
    },
  });
}

class HoursForm extends StatelessWidget {
  const HoursForm({super.key, required this.draft});
  final HoursDraft draft;

  Future<void> _pick(
    BuildContext context,
    String day,
    int index,
    bool start,
  ) async {
    final w = draft.weekly[day]![index];
    final value = await showHueTime(
      context,
      title: '${_days[day]}, ${start ? 'from' : 'until'}',
      value: start ? w.start : w.end,
      clearable: false,
    );
    if (value == null) return;
    draft.edit(
      () => draft.weekly[day]![index] = start
          ? (start: value, end: w.end)
          : (start: w.start, end: value),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('QUICK PICK', style: Hue.label()),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in _presets.keys)
              HueChip(
                name,
                selected: draft.matches(name),
                onTap: () => draft.usePreset(name),
              ),
          ],
        ),
        const SizedBox(height: 18),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (final d in _days.entries)
                _day(context, d.key, d.value, d.key != 'mon'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                'Most calls in a day',
                style: Hue.body(14, weight: FontWeight.w600),
              ),
            ),
            HueCounter(
              text: draft.maxPerDay == 0 ? 'Any' : '${draft.maxPerDay}',
              lessLabel: 'Fewer calls',
              moreLabel: 'More calls',
              onLess: draft.maxPerDay == 0
                  ? null
                  : () => draft.edit(() => draft.maxPerDay--),
              onMore: draft.maxPerDay >= 12
                  ? null
                  : () => draft.edit(() => draft.maxPerDay++),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('YOUR TIME ZONE', style: Hue.label()),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final z in {
              ..._zones,
              if (!_zones.containsKey(draft.timezone))
                draft.timezone: draft.timezone.replaceAll('_', ' '),
            }.entries)
              HueChip(
                z.value,
                selected: z.key == draft.timezone,
                onTap: () => draft.edit(() => draft.timezone = z.key),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Travellers see these times in their own time zone. Calls can be booked from 2 hours ahead, up to 3 weeks out, with a 10 minute gap between them.',
          style: Hue.body(12, color: Hue.muted),
        ),
      ],
    ),
  );

  Widget _day(BuildContext context, String key, String name, bool line) {
    final list = draft.weekly[key] ?? const <HourWindow>[];
    return Container(
      decoration: BoxDecoration(
        border: line ? Border(top: BorderSide(color: Hue.hair)) : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 86,
            child: Text(name, style: Hue.body(13, weight: FontWeight.w600)),
          ),
          Expanded(
            child: list.isEmpty
                ? Text('Off', style: Hue.body(13, color: Hue.faint))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < list.length; i++)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              _time(context, key, i, true, list[i].start),
                              Text('to', style: Hue.body(12, color: Hue.muted)),
                              _time(context, key, i, false, list[i].end),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          Semantics(
            label: '$name calls',
            child: Switch.adaptive(
              value: list.isNotEmpty,
              activeTrackColor: Hue.brand,
              onChanged: (v) => draft.edit(
                () => draft.weekly[key] = v
                    ? [(start: '18:00', end: '21:00')]
                    : [],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _time(
    BuildContext context,
    String day,
    int i,
    bool start,
    String value,
  ) => TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      foregroundColor: Hue.link,
    ),
    onPressed: () => _pick(context, day, i, start),
    child: Text(
      clockLabel(value),
      style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
    ),
  );
}
