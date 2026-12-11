import 'prototype_models.dart';

/// Read-only catalogue. A later API repository can implement the same shape.
abstract class PrototypeCatalog {
  List<MockCreator> creators();
  List<MockDay> japanTrip();
  List<MockHue> hues();
  List<MockReel> sampleReels();
}

class MockPrototypeCatalog implements PrototypeCatalog {
  const MockPrototypeCatalog();

  @override
  List<MockCreator> creators() => _creators;

  @override
  List<MockDay> japanTrip() => _japan;

  @override
  List<MockHue> hues() => _hues;

  @override
  List<MockReel> sampleReels() => _reels;
}

const _preview = [
  (title: 'Tokyo arrival, Shinjuku nights', stops: ['Omoide Yokocho', 'Golden Gai', 'Free city deck']),
  (title: 'Old Tokyo', stops: ['Yanaka Ginza', 'Nezu Shrine', 'Kappabashi']),
  (title: 'Kyoto by bike', stops: ['Nishiki Market', 'Kamo River', 'Pontocho dinner']),
  (title: 'North Kyoto', stops: ['Kurama–Kibune hike', 'Kibune river lunch']),
  (title: 'Nara & Uji', stops: ['Byodo-in', 'Matcha in Uji', 'Naramachi']),
];

const _creators = [
  MockCreator(
    id: 'meera',
    name: 'Meera Rao',
    handle: '@wanderwithmeera',
    bio: 'Slow travel, food and trains. 41 countries.',
    followers: '182K',
    itineraries: [
      MockItinerary(
        id: 'jp10',
        title: '10 days of Japan by rail',
        priceInr: 499,
        days: 10,
        places: 46,
        destination: 'Japan',
        preview: _preview,
      ),
      MockItinerary(
        id: 'bali7',
        title: 'Bali slow week',
        priceInr: 0,
        days: 7,
        places: 28,
        destination: 'Bali',
        preview: _preview,
      ),
    ],
  ),
  MockCreator(
    id: 'kabir',
    name: 'Kabir Sethi',
    handle: '@kabirontheroad',
    bio: 'Budget trips, early mornings, no queues.',
    followers: '96K',
    itineraries: [
      MockItinerary(
        id: 'kyoto5',
        title: 'Kyoto in 5 calm days',
        priceInr: 0,
        days: 5,
        places: 22,
        destination: 'Japan',
        preview: _preview,
      ),
    ],
  ),
  MockCreator(
    id: 'tp',
    name: 'Two Passports',
    handle: '@twopassports',
    bio: 'A couple eating their way around Asia.',
    followers: '241K',
    itineraries: [
      MockItinerary(
        id: 'osaka4',
        title: 'Osaka & Nara food trail',
        priceInr: 299,
        days: 4,
        places: 31,
        destination: 'Japan',
        preview: _preview,
      ),
    ],
  ),
];

const _reels = [
  MockReel(title: 'Tokyo neighbourhoods worth the walk', handle: '@wanderwithmeera', places: 4),
  MockReel(title: 'Kyoto mornings without crowds', handle: '@kabirontheroad', places: 3),
  MockReel(title: 'Osaka street food crawl', handle: '@twopassports', places: 3),
];

const _hues = [
  MockHue(title: 'Kyoto at 6 am', handle: '@kabirontheroad', seconds: 34, color: 0xFF1F6F80),
  MockHue(title: 'Ramen you queue for', handle: '@wanderwithmeera', seconds: 38, color: 0xFF12232A),
  MockHue(title: 'Hakone in one day', handle: '@wanderwithmeera', seconds: 42, color: 0xFF5B49B5),
  MockHue(title: 'Osaka after dark', handle: '@twopassports', seconds: 46, color: 0xFF8A3B12),
  MockHue(title: 'Nara deer etiquette', handle: '@twopassports', seconds: 50, color: 0xFF1E6B4A),
  MockHue(title: 'Tokyo on ₹5k a day', handle: '@kabirontheroad', seconds: 54, color: 0xFF33454C),
];

MockItem _item(
  String id,
  String time,
  MockKind kind,
  String title, {
  String subtitle = '',
  String tip = '',
  int? price,
  String commute = '',
  List<String> legs = const [],
}) =>
    MockItem(
      id: id,
      time: time,
      kind: kind,
      title: title,
      subtitle: subtitle,
      tip: tip,
      price: price,
      commute: commute,
      legs: legs,
    );

final _japan = <MockDay>[
  MockDay(
    date: 'Fri 12 Mar',
    city: 'Tokyo',
    title: 'Arrive · Shinjuku nights',
    items: [
      _item('f1', '08:40', MockKind.flight, 'Air India AI 306 · BLR → NRT', subtitle: '2 adults · Economy', price: 46000, tip: 'Overnight flight. Drop bags at the hotel first.', legs: const ['AI 504 BLR → DEL', 'Layover 2h 15m in Delhi', 'AI 306 DEL → NRT']),
      _item('t1', '09:45', MockKind.transfer, 'Narita → Shinjuku', subtitle: 'Airport limousine bus · ~2 h', commute: '8 min walk'),
      _item('s1', '12:00', MockKind.stay, 'Hotel Gracery Shinjuku', subtitle: 'Check-in 14:00 · 4 nights', price: 62000, tip: 'Bag drop from 08:00.'),
      _item('p1', '18:30', MockKind.food, 'Omoide Yokocho', subtitle: 'Yakitori alley', price: 3000, tip: 'Cash only at most stalls.'),
    ],
  ),
  MockDay(
    date: 'Sat 13 Mar',
    city: 'Tokyo',
    title: 'Shibuya & Toyosu',
    items: [
      _item('p2', '09:00', MockKind.place, 'Meiji Jingu', subtitle: 'Shrine walk · 1 h', price: 0, commute: '15 min walk'),
      _item('p3', '11:00', MockKind.place, 'Shibuya Crossing & Hachiko', price: 0, commute: '25 min train'),
      _item('a1', '14:00', MockKind.activity, 'teamLab Planets', subtitle: 'Toyosu · 2 h', price: 6400, tip: 'Wear shorts. You walk through water.', commute: '30 min train'),
      _item('a2', '18:00', MockKind.activity, 'Shibuya Sky', subtitle: 'Rooftop · sunset slot', price: 3800),
    ],
  ),
  MockDay(
    date: 'Sun 14 Mar',
    city: 'Tokyo',
    title: 'Asakusa & Skytree',
    items: [
      _item('p4', '08:30', MockKind.place, 'Senso-ji', price: 0),
      _item('p5', '10:00', MockKind.food, 'Nakamise snacks', price: 1200, commute: '20 min walk'),
      _item('a3', '15:00', MockKind.activity, 'Tokyo Skytree', price: 4200, tip: 'Book the Tembo Galleria combo.'),
    ],
  ),
  MockDay(
    date: 'Mon 15 Mar',
    city: 'Hakone',
    title: 'Hakone day trip',
    items: [
      _item('t2', '08:00', MockKind.transfer, 'Romancecar Shinjuku → Hakone', price: 4600, tip: 'Sit on the right for Fuji.'),
      _item('a4', '10:00', MockKind.activity, 'Hakone loop (Free Pass)', price: 12000),
      _item('p6', '14:00', MockKind.place, 'Lake Ashi & Hakone Shrine', price: 0),
    ],
  ),
  MockDay(
    date: 'Tue 16 Mar',
    city: 'Kyoto',
    title: 'Into Kyoto',
    items: [
      _item('t3', '09:00', MockKind.transfer, 'Shinkansen Tokyo → Kyoto', price: 28000),
      _item('s2', '14:00', MockKind.stay, 'Ryokan Yachiyo', subtitle: '2 nights · Nanzen-ji', price: 36000),
      _item('p7', '16:30', MockKind.place, 'Fushimi Inari', price: 0),
    ],
  ),
  MockDay(
    date: 'Wed 17 Mar',
    city: 'Kyoto',
    title: 'Arashiyama & Gion',
    items: [
      _item('p8', '07:30', MockKind.place, 'Arashiyama Bamboo Grove', price: 0, commute: '40 min train'),
      _item('a5', '15:00', MockKind.activity, 'Tea ceremony in Gion', price: 5000),
    ],
  ),
  MockDay(
    date: 'Thu 18 Mar',
    city: 'Nara',
    title: 'Nara day trip',
    items: [
      _item('t4', '09:00', MockKind.transfer, 'JR Nara line', price: 1600),
      _item('p9', '10:30', MockKind.place, 'Nara Park & Todai-ji', price: 1600),
    ],
  ),
  MockDay(
    date: 'Fri 19 Mar',
    city: 'Osaka',
    title: 'Osaka food night',
    items: [
      _item('s3', '13:00', MockKind.stay, 'Cross Hotel Osaka', price: 22000),
      _item('p10', '19:00', MockKind.food, 'Dotonbori street food', price: 3500),
    ],
  ),
  MockDay(
    date: 'Sat 20 Mar',
    city: 'Osaka',
    title: 'Market & fly home',
    items: [
      _item('p11', '09:00', MockKind.food, 'Kuromon Market', price: 2000, commute: 'Haruka train 50 min'),
      _item('f2', '17:40', MockKind.flight, 'Air India AI 315 · KIX → BLR', subtitle: '2 adults · Economy', price: 44000),
    ],
  ),
];
