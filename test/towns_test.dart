import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/shared/towns.dart';
import 'package:travelhues_mapp/shared/where.dart';

void main() {
  final towns = Towns.parse(
    File('assets/towns/towns.json').readAsStringSync(),
  );
  String first(String town) =>
      towns.airportsOf(towns.named(town)!).first.airport.code;

  test('the town the phone is in', () {
    String? at(double lat, double lng) => towns.near(Where(lat, lng))?.name;
    expect(at(12.935, 77.624), 'Bengaluru');
    expect(at(12.31, 76.65), 'Mysuru');
    expect(at(28.61, 77.21), anyOf('Delhi', 'New Delhi'));
    expect(at(28.46, 77.03), 'Gurugram');
    expect(at(19.2, 72.97), 'Thane');
    expect(at(1.3, 103.85), 'Singapore');
    // In the middle of the sea.
    expect(at(0, -30), isNull);
  });

  test('the airport people of a town use', () {
    for (final (town, code) in [
      ('Bengaluru', 'BLR'),
      ('Mysuru', 'MYQ'),
      ('Udupi', 'IXE'),
      ('Gurugram', 'DEL'),
      // Hindon is closer, with a handful of flights.
      ('Ghaziabad', 'DEL'),
      ('Thane', 'BOM'),
      ('Pune', 'PNQ'),
      ('Kochi', 'COK'),
    ]) {
      expect(first(town), code, reason: town);
    }
    final mysuru = towns.airportsOf(towns.named('Mysuru')!);
    expect(mysuru.map((a) => a.airport.code), contains('BLR'));
    expect(mysuru.length, lessThanOrEqualTo(4));
    // Every town has one, however far.
    for (final name in ['Leh', 'Port Blair', 'Honolulu', 'Dubai']) {
      final town = towns.search(name).first;
      expect(towns.airportsOf(town), isNotEmpty, reason: name);
    }
  });

  test('towns by name, old name, part of a name or airport code', () {
    String? find(String text) => towns.search(text).firstOrNull?.name;
    expect(find('bang'), isNotNull);
    expect(find('bangalore'), 'Bengaluru');
    expect(find('Mysore'), 'Mysuru');
    expect(find('gurgaon'), 'Gurugram');
    expect(find('trichy'), 'Tiruchirappalli');
    expect(find('manipal'), 'Manipal');
    expect(find('sao paulo'), 'São Paulo');
    expect(find('BLR'), isNotNull);
    expect(find('x'), isNull);
    expect(find('nowhereville'), isNull);
    expect(towns.search('a b'), isA<List<Town>>());
  });
}
