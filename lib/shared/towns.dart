import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'where.dart';

class Town {
  const Town(this.name, this.country, this.at, this._reach, this._other);
  final String name;

  /// Two letters.
  final String country;
  final Where at;

  /// How far around it people still say they live there. 0: part of a city,
  /// found by name only.
  final double _reach;
  final String _other;
}

class Airport {
  const Airport(this.code, this.name, this.country, this.at, this._size);
  final String code;
  final String name;
  final String country;
  final Where at;
  final String _size;

  /// As many kilometres as people travel further for more flights.
  double get _fewer => switch (_size) {
    'l' => 0,
    'm' => 40,
    _ => 120,
  };
}

typedef AirportNear = ({Airport airport, int km});

/// Towns and the airports around them, from a list in the app: looking them up
/// tells nobody where someone is.
class Towns {
  Towns(this._towns, this._airports);
  final List<Town> _towns;
  final List<Airport> _airports;

  late final _names = [
    for (final t in _towns) foldName('${t.name} ${t._other}'),
  ];

  factory Towns.parse(String json) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    List<List<String>> rows(String key) => [
      for (final r in m[key] as List) (r as String).split('|'),
    ];
    Where at(List<String> r, int i) =>
        Where(double.parse(r[i]), double.parse(r[i + 1]));
    return Towns(
      [
        for (final r in rows('towns'))
          Town(r[0], r[1], at(r, 2), switch (r[4]) {
            '3' => 20,
            '2' => 9,
            '1' => 4,
            '0' => 2,
            _ => 0,
          }, r.length > 5 ? r[5] : ''),
      ],
      [
        for (final r in rows('airports'))
          Airport(r[0], r[1], r[2], at(r, 3), r[5]),
      ],
    );
  }

  /// Names that start with [text] first, then those with a word that does.
  /// Large towns come before small ones. An airport code finds its town.
  List<Town> search(String text, {int most = 6}) {
    final q = foldName(text);
    if (q.length < 2) return const [];
    final first = <Town>[];
    final later = <Town>[];
    if (q.length == 3) {
      final code = _airports
          .where((a) => a.code == q.toUpperCase())
          .firstOrNull;
      final town = code == null ? null : near(code.at);
      if (town != null) first.add(town);
    }
    for (final (i, name) in _names.indexed) {
      if (first.length >= most) break;
      if (first.contains(_towns[i])) continue;
      if (name.startsWith(q)) {
        first.add(_towns[i]);
      } else if (later.length < most && name.contains(' $q')) {
        later.add(_towns[i]);
      }
    }
    return [...first, ...later].take(most).toList();
  }

  /// The town someone is in. Null: none within 80 km.
  Town? near(Where where) {
    Town? best;
    var least = double.infinity;
    for (final t in _towns) {
      if (t._reach == 0 || (t.at.lat - where.lat).abs() > 1) continue;
      final km = where.kmTo(t.at.lat, t.at.lng);
      if (km <= 80 && km / t._reach < least) {
        best = t;
        least = km / t._reach;
      }
    }
    return best;
  }

  Town? named(String name) {
    final q = foldName(name);
    return q.isEmpty
        ? null
        : _towns.where((t) => foldName(t.name) == q).firstOrNull;
  }

  Airport? airport(String code) =>
      _airports.where((a) => a.code == code.toUpperCase()).firstOrNull;

  /// The airports people of [town] use, the likeliest first: a large one a bit
  /// further away beats a small one next door. Never empty.
  List<AirportNear> airportsOf(Town town, {int most = 4}) {
    final all = [
      for (final a in _airports)
        (a: a, km: town.at.kmTo(a.at.lat, a.at.lng)),
    ]..sort((x, y) => (x.km + x.a._fewer).compareTo(y.km + y.a._fewer));
    final close = all.where((x) => x.km <= 300).take(most).toList();
    return [
      for (final x in close.isEmpty ? all.take(1) : close)
        (airport: x.a, km: x.km.round()),
    ];
  }
}

const _marks = {
  'a': 'àáâãäåāăą', 'c': 'çćč', 'd': 'ďđ', 'e': 'èéêëēėęě', 'g': 'ğģ',
  'h': 'ḩḥ', 'i': 'ìíîïīįı', 'k': 'ķ', 'l': 'ļł', 'n': 'ñńņňṇ',
  'o': 'òóôõöøōőơ', 'r': 'ŕřṛ', 's': 'śşšșṣ', 't': 'ţťțṭ',
  'u': 'ùúûüūůűųư', 'y': 'ýÿ', 'z': 'źżžẕ',
};
final _plain = {
  for (final MapEntry(key: letter, value: marked) in _marks.entries)
    for (final c in marked.split('')) c: letter,
};

/// Lower case and without accents, so that "sao paulo" finds São Paulo.
String foldName(String text) => text
    .trim()
    .toLowerCase()
    .split('')
    .map((c) => _plain[c] ?? c)
    .join();

final townsProvider = FutureProvider<Towns>(
  (ref) async => compute(
    Towns.parse,
    await rootBundle.loadString('assets/towns/towns.json', cache: false),
  ),
);
