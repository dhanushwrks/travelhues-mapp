import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/planner/booking_card.dart';
import 'package:travelhues_mapp/features/planner/day_parts.dart';
import 'package:travelhues_mapp/features/planner/on_the_way.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/trip_reminders.dart';

const _flight = {
  'id': 'fly',
  'day': 4,
  'kind': 'Flight',
  'title': 'BKK to BLR',
  'time': '02:00',
  'booking': 'attached',
  'details': {'arrive': '04:30'},
  'ride': {
    'airport': {'code': 'BKK', 'name': 'Bangkok Suvarnabhumi'},
    'sure': true,
    'hoursBefore': 3,
    'beThereBy': '23:00',
    'dayBefore': true,
  },
};
const _leaves = {
  'itemId': 'fly',
  'kind': 'Flight',
  'title': 'BKK to BLR',
  'time': '02:00',
};

/// Bangkok, 10 to 12 January 2100. [night]: they fly home at 02:00 on the 13th.
Map<String, dynamic> _trip({
  bool night = true,
  String year = '2100',
  String sleeps = '',
}) => {
  'id': 'p1',
  'title': 'Thailand trip',
  'destination': 'Thailand',
  'startDate': '$year-01-10',
  'endDate': '$year-01-${night ? 13 : 12}',
  'answers': {'who': 'Solo', 'dateMode': 'specific'},
  'progress': {'startedAt': '$year-01-10T01:00:00Z', 'endedAt': ''},
  'days': [
    for (var n = 1; n <= 3; n++)
      {
        'n': n,
        'date': '$year-01-${9 + n}',
        'dow': 'Sun',
        'num': '${9 + n}',
        'label': 'Sun ${9 + n} Jan',
        'place': 'Bangkok',
        'country': 'Thailand',
        'last': n == 3,
        'items': <Object>[],
        if (n == 3 && night) 'leaves': _leaves,
        if (n == 3 && sleeps.isNotEmpty)
          'stays': {
            'sleeps': {'title': sleeps},
          },
      },
    if (night)
      {
        'n': 4,
        'date': '$year-01-13',
        'label': 'Wed 13 Jan',
        'place': 'Home',
        'homeward': true,
        'items': [_flight],
      },
  ],
};

FoundBooking _found(String time, {String kind = 'Flight', String after = ''}) =>
    FoundBooking.fromJson({
      'kind': kind,
      'title': 'BKK to BLR',
      'date': '2100-01-13',
      'dateLabel': 'Wed 13 Jan',
      'time': time,
      'day': 4,
      'after': after,
    });

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
);

void main() {
  test('a way home can go on the day after the trip, anything else cannot', () {
    final days = PlanView.fromJson(_trip(night: false)).days;
    final open = daysFor(days, _found('02:00'));
    expect(open.last.n, 4);
    expect((open.last.date, open.last.homeward), ('2100-01-13', true));
    expect(open.last.label, contains('13 Jan'));
    expect(daysFor(days, _found('02:00', kind: 'Stay')), days);
    // It is on the trip already.
    final saved = PlanView.fromJson(_trip()).days;
    expect(daysFor(saved, _found('02:00')), saved);
    expect(afterTripWords(saved, _found('02:00'), 4), '');
  });

  testWidgets('the card says what the ticket does to the trip', (tester) async {
    final days = PlanView.fromJson(_trip(night: false)).days;
    Future<void> card(FoundBooking b, {int day = 4}) => _pump(
      tester,
      BookingCard(
        row: BookingDraft(b),
        many: false,
        day: day,
        days: days,
        onChanged: () {},
      ),
    );
    const night = 'You leave in the night, so you need no hotel on day 3.';
    const longer = 'Your trip gets one day longer, with a night more to book.';
    await card(_found('02:00', after: 'night'));
    expect(find.text(night), findsOneWidget);
    expect(find.textContaining('not on this trip'), findsNothing);
    await card(_found('10:00', after: 'day'));
    expect(find.text(longer), findsOneWidget);
    await card(_found('07:00', after: 'night'));
    expect(find.text('This is on the day you get home.'), findsOneWidget);
    await card(_found('02:00'), day: 3);
    expect(find.text(night), findsNothing);
    expect(find.text(longer), findsNothing);
  });

  testWidgets('the last evening says when they leave', (tester) async {
    Future<void> evening(Map<String, dynamic> json) {
      final plan = PlanView.fromJson(json);
      return _pump(
        tester,
        LeavesTonight(plan: plan, day: plan.days[2], onTap: (_) {}),
      );
    }

    await evening(_trip());
    expect(find.text('Your flight leaves at 02:00'), findsOneWidget);
    expect(
      find.text(
        'Be at Bangkok Suvarnabhumi airport by 23:00. No hotel needed tonight.',
      ),
      findsOneWidget,
    );
    await evening(_trip(sleeps: 'Riverside'));
    expect(find.textContaining('No hotel needed'), findsNothing);
    await evening(_trip(year: '2025'));
    expect(find.text('Your flight left at 02:00'), findsOneWidget);
    expect(find.text('You slept on the way.'), findsOneWidget);
  });

  test('a last day with only that flight is the way home', () {
    PlanDay day(List<Object> items) => PlanDay.fromJson({
      'n': 4,
      'place': 'Bangkok',
      'last': true,
      'items': items,
    });
    expect(dayTitle(day([_flight])), 'Back home');
    expect(
      dayTitle(
        day([
          {..._flight, 'time': '14:00'},
        ]),
      ),
      'Bangkok',
    );
  });

  test('the reminder goes by the clock of the place they leave', () {
    // 02:00 in Bangkok is 19:00 UTC the day before; five hours ahead of it.
    final all = remindersFor(
      PlanView.fromJson(_trip()),
      DateTime.utc(2100, 1, 12),
    );
    expect(
      all.firstWhere((r) => r.title == 'BKK to BLR, 02:00').at,
      DateTime.utc(2100, 1, 12, 14),
    );
  });
}
