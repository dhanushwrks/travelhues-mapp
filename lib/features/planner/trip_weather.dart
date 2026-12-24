import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'attachments.dart' show openExternal;
import 'planner_models.dart';
import 'planner_repository.dart';

/// The weather of one day of a trip: the forecast when it is close, otherwise
/// what the month is usually like there.
class DayWeather {
  const DayWeather({
    required this.n,
    required this.place,
    required this.forecast,
    required this.sky,
    required this.high,
    required this.low,
    required this.words,
    this.rainChance,
    this.month = '',
  });
  factory DayWeather.fromJson(Map<String, dynamic> m) => DayWeather(
    n: (m['n'] as num).toInt(),
    place: '${m['place'] ?? ''}',
    forecast: m['kind'] == 'forecast',
    sky: '${m['sky'] ?? ''}',
    high: (m['high'] as num).round(),
    low: (m['low'] as num).round(),
    words: '${m['words'] ?? ''}',
    rainChance: (m['rainChance'] as num?)?.round(),
    month: '${m['month'] ?? ''}',
  );
  final int n;
  final String place;
  final bool forecast;
  final String sky;
  final int high;
  final int low;
  final String words;

  /// Percent, in a forecast only.
  final int? rainChance;

  /// The month that "usual" is about.
  final String month;

  /// "20° to 33°, mostly dry".
  String get line => [
    '$low° to $high°',
    if (words.isNotEmpty) '${words[0].toLowerCase()}${words.substring(1)}',
  ].join(', ');

  /// An average is not a promise: always say which of the two it is.
  String get about => forecast
      ? 'Forecast${(rainChance ?? 0) > 0 ? ', $rainChance% chance of rain' : ''}'
      : 'Usual for $month';
}

class TripWeather {
  const TripWeather({this.days = const {}, this.sources = const []});
  factory TripWeather.fromJson(Map<String, dynamic> m) => TripWeather(
    days: {
      for (final d in (m['days'] as List? ?? const []))
        ((d as Map)['n'] as num).toInt(): DayWeather.fromJson(d.cast()),
    },
    sources: [
      for (final s in (m['sources'] as List? ?? const []))
        (label: '${(s as Map)['label'] ?? ''}', url: '${s['url'] ?? ''}'),
    ],
  );

  /// By day number. Days without weather are not in it.
  final Map<int, DayWeather> days;
  final List<({String label, String url})> sources;
}

/// Asked again when the dates or places of the trip change. No weather is no
/// reason to bother anyone, so nothing says that it failed.
final tripWeatherProvider = FutureProvider.autoDispose
    .family<TripWeather, ({String id, String days})>(
      (ref, ask) => ask.days.isEmpty
          ? const TripWeather()
          : ref.watch(plannerRepositoryProvider).weather(ask.id),
      retry: (_, _) => null,
    );

TripWeather watchWeather(WidgetRef ref, String planId, PlanView plan) =>
    ref
        .watch(
          tripWeatherProvider((
            id: planId,
            days: [
              for (final d in plan.days)
                if (d.date.isNotEmpty) '${d.date} ${d.place}',
            ].join('|'),
          )),
        )
        .asData
        ?.value ??
    const TripWeather();

class WeatherIcon extends StatelessWidget {
  const WeatherIcon(this.sky, {super.key, this.size = 18, this.color});
  final String sky;
  final double size;

  /// Null: the colour of the weather itself.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final (icon, own) = switch (sky) {
      'sun' => (Icons.wb_sunny_rounded, Hue.orange),
      'partly' => (Icons.wb_cloudy_rounded, Hue.orange),
      'rain' => (Icons.water_drop_rounded, _rain),
      'storm' => (Icons.thunderstorm_rounded, _rain),
      'snow' => (Icons.ac_unit_rounded, _rain),
      'fog' => (Icons.foggy, Hue.muted),
      _ => (Icons.cloud_rounded, Hue.muted),
    };
    return Icon(icon, size: size, color: color ?? own);
  }

  static Color get _rain =>
      Hue.dark ? const Color(0xFF7DBBDD) : const Color(0xFF2B6C8F);
}

/// Under "Day 1" and its date. A tap shows every day of the trip.
class DayWeatherLine extends StatelessWidget {
  const DayWeatherLine({super.key, required this.plan, required this.weather, required this.day});
  final PlanView plan;
  final TripWeather weather;
  final int day;

  @override
  Widget build(BuildContext context) {
    final w = weather.days[day];
    if (w == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: 'Weather on day $day: ${w.line}. ${w.about}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showTripWeather(context, plan, weather),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              WeatherIcon(w.sky, size: 22),
              const SizedBox(width: 8),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: w.line,
                    style: Hue.body(14, weight: FontWeight.w600),
                    children: [
                      TextSpan(
                        text: '  ${w.about}',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 18, color: Hue.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Google and NASA ask to be named next to their numbers.
class WeatherCredits extends StatelessWidget {
  const WeatherCredits(this.weather, {super.key});
  final TripWeather weather;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final s in weather.sources)
        InkWell(
          onTap: s.url.isEmpty ? null : () => openExternal(context, s.url),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(s.label, style: Hue.body(12, color: Hue.muted)),
          ),
        ),
    ],
  );
}

Future<void> showTripWeather(BuildContext context, PlanView plan, TripWeather weather) {
  final days = [
    for (final d in plan.days)
      if (weather.days[d.n] case final w?) (d, w),
  ];
  final usual = days.any((e) => !e.$2.forecast);
  return showHueSheet<void>(
    context,
    title: 'Weather',
    sub: plan.summary.dateRange,
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (d, w)) in days.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: Hue.hair)),
            ),
            child: MergeSemantics(
              child: Row(
                children: [
                  WeatherIcon(w.sky, size: 26),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${d.label}, ${d.place}',
                          style: Hue.body(14, weight: FontWeight.w700),
                        ),
                        Text(
                          '${w.words.isEmpty ? '' : '${w.words}. '}${w.about}',
                          style: Hue.body(13, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('${w.high}°', style: Hue.body(16, weight: FontWeight.w700)),
                  const SizedBox(width: 6),
                  Text('${w.low}°', style: Hue.body(14, color: Hue.muted)),
                ],
              ),
            ),
          ),
        if (usual) ...[
          const SizedBox(height: 10),
          Text(
            '"Usual" is the average of 25 years, not a forecast. The forecast can only show about ten days ahead, so look again closer to the trip.',
            style: Hue.body(13, color: Hue.ink2, height: 1.45),
          ),
        ],
        const SizedBox(height: 10),
        WeatherCredits(weather),
      ],
    ),
  );
}
