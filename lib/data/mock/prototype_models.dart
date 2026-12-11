/// Sample traveller data from the clickable prototype. Nothing here is live.
library;

enum MockKind { flight, transfer, stay, place, activity, food }

class MockItem {
  const MockItem({
    required this.id,
    required this.time,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.tip = '',
    this.price,
    this.commute = '',
    this.legs = const [],
    this.tag = '',
  });

  final String id;
  final String time;
  final MockKind kind;
  final String title;
  final String subtitle;
  final String tip;
  final int? price;
  final String commute;
  final List<String> legs;
  final String tag;

  bool get movable => kind == MockKind.place || kind == MockKind.food || kind == MockKind.activity;

  String get kindLabel => switch (kind) {
        MockKind.flight => 'Flight',
        MockKind.transfer => 'Transfer',
        MockKind.stay => 'Stay · check-in',
        MockKind.place => 'Place',
        MockKind.activity => 'Activity',
        MockKind.food => 'Food',
      };

  MockItem copyWith({String? time, String? tag, int? price, String? title}) => MockItem(
        id: id,
        time: time ?? this.time,
        kind: kind,
        title: title ?? this.title,
        subtitle: subtitle,
        tip: tip,
        price: price ?? this.price,
        commute: commute,
        legs: legs,
        tag: tag ?? this.tag,
      );
}

class MockDay {
  const MockDay({
    required this.date,
    required this.city,
    required this.title,
    required this.items,
  });

  final String date;
  final String city;
  final String title;
  final List<MockItem> items;

  MockDay copyWith({String? title, List<MockItem>? items}) => MockDay(
        date: date,
        city: city,
        title: title ?? this.title,
        items: items ?? this.items,
      );
}

class MockItinerary {
  const MockItinerary({
    required this.id,
    required this.title,
    required this.priceInr,
    required this.days,
    required this.places,
    required this.destination,
    required this.preview,
  });

  final String id;
  final String title;
  final int priceInr;
  final int days;
  final int places;
  final String destination;

  /// First days shown before unlock. Later days are blurred.
  final List<({String title, List<String> stops})> preview;

  bool get free => priceInr == 0;
}

class MockCreator {
  const MockCreator({
    required this.id,
    required this.name,
    required this.handle,
    required this.bio,
    required this.followers,
    required this.itineraries,
  });

  final String id;
  final String name;
  final String handle;
  final String bio;
  final String followers;
  final List<MockItinerary> itineraries;
}

class MockReel {
  const MockReel({required this.title, required this.handle, required this.places});

  final String title;
  final String handle;
  final int places;
}

class MockHue {
  const MockHue({required this.title, required this.handle, required this.seconds, required this.color});

  final String title;
  final String handle;
  final int seconds;
  final int color;
}

class TripCost {
  const TripCost({required this.total, required this.byCategory, required this.unpriced, required this.top});

  final int total;
  final Map<String, int> byCategory;
  final int unpriced;
  final List<MockItem> top;
}

String categoryOf(MockKind kind) => switch (kind) {
      MockKind.flight => 'Flights',
      MockKind.stay => 'Stays',
      MockKind.activity => 'Activities',
      _ => 'Other',
    };

TripCost summarizeTrip(List<MockDay> days) {
  final cats = {'Flights': 0, 'Stays': 0, 'Activities': 0, 'Other': 0};
  var unpriced = 0;
  final priced = <MockItem>[];
  for (final day in days) {
    for (final item in day.items) {
      if (item.price == null) {
        unpriced++;
      } else {
        cats[categoryOf(item.kind)] = cats[categoryOf(item.kind)]! + item.price!;
        if (item.price! > 0) priced.add(item);
      }
    }
  }
  priced.sort((a, b) => b.price!.compareTo(a.price!));
  final total = cats.values.fold<int>(0, (sum, value) => sum + value);
  return TripCost(total: total, byCategory: cats, unpriced: unpriced, top: priced.take(6).toList());
}

class AssistantProposal {
  const AssistantProposal({
    required this.id,
    required this.title,
    required this.before,
    required this.after,
    required this.apply,
  });

  final String id;
  final String title;
  final String before;
  final String after;
  final List<MockDay> Function(List<MockDay> days) apply;
}

/// Canned replies. [query] is whatever the traveller typed or tapped.
List<AssistantProposal> proposalsFor(String query, List<MockDay> days) {
  final text = query.toLowerCase();
  if (text.contains('relax') || text.contains('slower') || text.contains('move')) {
    return [
      AssistantProposal(
        id: 'move-teamlab',
        title: 'Move teamLab Planets to Day 3',
        before: 'Day 2 afternoon is packed',
        after: 'Day 3 at 15:00, after Senso-ji',
        apply: (current) => _move(current, 'a1', 2, '15:00'),
      ),
    ];
  }
  if (text.contains('food') || text.contains('ramen')) {
    return [
      AssistantProposal(
        id: 'add-ramen',
        title: 'Add Ichiran Ramen Shibuya on Day 2',
        before: 'No dinner after Shibuya Sky',
        after: '20:00 · 5 min walk · ₹2,200',
        apply: (current) => _insert(
          current,
          1,
          const MockItem(
            id: 'ichiran',
            time: '20:00',
            kind: MockKind.food,
            title: 'Ichiran Ramen Shibuya',
            subtitle: 'Tonkotsu ramen · solo booths',
            tip: 'Open 24 h; the queue is shortest after 21:00.',
            price: 2200,
            tag: 'Assistant',
          ),
        ),
      ),
    ];
  }
  if (text.contains('budget') || text.contains('cheaper') || text.contains('remove')) {
    return [
      AssistantProposal(
        id: 'cheaper-stay',
        title: 'Switch the Shinjuku hotel to a cheaper inn',
        before: 'Hotel Gracery Shinjuku · ₹62,000',
        after: 'Sotetsu Fresa Inn · ₹38,000',
        apply: (current) => _retitle(
          current,
          's1',
          title: 'Sotetsu Fresa Inn Shinjuku',
          price: 38000,
        ),
      ),
    ];
  }
  return [
    AssistantProposal(
      id: 'note',
      title: 'Add a note on Day 1',
      before: 'No assistant note yet',
      after: 'Tip saved on the arrival flight',
      apply: (current) => _insert(
        current,
        0,
        MockItem(
          id: 'note-${text.hashCode}',
          time: '21:00',
          kind: MockKind.place,
          title: 'Note from you',
          subtitle: query,
          tip: 'Saved by the plan assistant. Sample only.',
          price: 0,
          tag: 'Assistant',
        ),
      ),
    ),
  ];
}

List<MockDay> _move(List<MockDay> days, String id, int toDay, String time) {
  MockItem? found;
  final stripped = <MockDay>[];
  for (final day in days) {
    final kept = <MockItem>[];
    for (final item in day.items) {
      if (item.id == id) {
        found = item;
      } else {
        kept.add(item);
      }
    }
    stripped.add(day.copyWith(items: kept));
  }
  if (found == null || toDay < 0 || toDay >= stripped.length) return days;
  return _insert(stripped, toDay, found.copyWith(time: time, tag: 'Assistant'));
}

List<MockDay> _insert(List<MockDay> days, int index, MockItem item) {
  return [
    for (var i = 0; i < days.length; i++)
      if (i == index) days[i].copyWith(items: [...days[i].items, item]) else days[i],
  ];
}

List<MockDay> _retitle(List<MockDay> days, String id, {required String title, required int price}) {
  return [
    for (final day in days)
      day.copyWith(
        items: [
          for (final item in day.items)
            if (item.id == id) item.copyWith(title: title, price: price, tag: 'Assistant') else item,
        ],
      ),
  ];
}

List<MockDay> removeItem(List<MockDay> days, String id) => [
      for (final day in days) day.copyWith(items: day.items.where((item) => item.id != id).toList()),
    ];
