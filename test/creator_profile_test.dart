import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/creator/creator_account_screen.dart';
import 'package:travelhues_mapp/features/studio/plan_reservations.dart';
import 'package:travelhues_mapp/features/studio/studio_providers.dart';
import 'package:travelhues_mapp/shared/models/glimpse.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/models/story.dart';

Spot _spot(String id, String type) => Spot.fromJson({'id': id, 'type': type, 'title': 'Find $id'});

Glimpse _hue(String id, Map<String, dynamic>? link) => Glimpse.fromJson({
      'id': id,
      'videoUrl': '/media/$id.mp4',
      'link': link,
    });

void main() {
  group('Person', () {
    test('reads the private profile fields from /me', () {
      final me = Person.fromJson({
        'role': 'tcc',
        'username': 'maya',
        'dateOfBirth': '1994-03-02',
        'hasPassword': false,
        'canChangeUsername': true,
      });
      expect(me.dateOfBirth, '1994-03-02');
      expect(me.hasPassword, isFalse);
      expect(me.canChangeUsername, isTrue);
    });

    test('creators may change their username when the API leaves it out', () {
      expect(Person.fromJson({'role': 'tcc'}).canChangeUsername, isTrue);
      expect(Person.fromJson({'role': 'traveler'}).canChangeUsername, isFalse);
    });
  });

  test('creator checklist lists what the public page is missing', () {
    final person = Person.fromJson({
      'role': 'tcc',
      'avatarUrl': '/media/a.jpg',
      'bio': 'I write slow travel guides for the hills.',
      'socials': [
        {'platform': 'instagram', 'url': 'https://instagram.com/maya'},
      ],
    });
    final missing = creatorProfileChecklist(person).where((e) => !e.$2).map((e) => e.$1);
    expect(missing, [
      'Cover picture',
      'Headline',
      'Countries you have been to',
      'How you explore',
      'Introduction video',
    ]);
  });

  group('pickStoryHighlight', () {
    test('takes the newest hue on the story or a find, never a plan', () {
      final hues = [
        _hue('plan', {'kind': 'itinerary', 'storySlug': 'goa', 'itinerarySlug': 'three-days'}),
        _hue('other', {'kind': 'story', 'storySlug': 'hampi'}),
        _hue('find', {'kind': 'spot', 'storySlug': 'goa', 'spotId': 'beach'}),
        _hue('story', {'kind': 'story', 'storySlug': 'goa'}),
      ];
      expect(pickStoryHighlight(hues, 'goa')?.id, 'find');
    });

    test('is null when no hue points at the story', () {
      expect(pickStoryHighlight([_hue('x', null)], 'goa'), isNull);
    });
  });

  group('reservations', () {
    final spots = [_spot('villa', 'stay'), _spot('scooty', 'rental'), _spot('kayak', 'activity')];

    test('a stay must link a stay find', () {
      expect(reservationProblem({'type': 'stay', 'title': 'Two nights'}, spots), 'Link a stay find');
      expect(reservationProblem({'type': 'stay', 'spotId': 'villa'}, spots), isNull);
    });

    test('a flight needs a title', () {
      expect(reservationProblem({'type': 'flight'}, spots), 'Add a title');
    });

    test('find options follow the type', () {
      expect(reservationFindOptions('experience', spots).map((s) => s.id), ['kayak']);
      expect(reservationFindOptions('flight', spots), isEmpty);
    });

    test('normalizing clamps days, fills the title and drops foreign fields', () {
      final out = normalizeReservation(
        {
          'id': 'r1',
          'type': 'stay',
          'spotId': 'villa',
          'fromDay': 1,
          'toDay': 9,
          'airline': 'IndiGo',
          'timeOfDay': 'Morning',
          'link': 'booking.com/villa',
          'estCostThb': 2400,
        },
        3,
        spots,
      );
      expect(out, {
        'id': 'r1',
        'type': 'stay',
        'title': 'Find villa',
        'fromDay': 1,
        'toDay': 2,
        'spotId': 'villa',
        'estCostThb': 2400,
        'link': 'https://booking.com/villa',
      });
      expect(reservationSummary(out), startsWith('Days 2–3 · about ₹'));
    });

    test('flights and experiences stay on one day', () {
      final out = normalizeReservation(
        {'type': 'flight', 'title': 'Delhi to Goa', 'fromDay': 0, 'toDay': 2, 'spotId': 'villa'},
        3,
        spots,
      );
      expect(out['toDay'], 0);
      expect(out.containsKey('spotId'), isFalse);
    });

    testWidgets('the sheet adds an experience on a chosen day', (tester) async {
      Map<String, dynamic>? saved;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ReservationSheet(initial: null, dayCount: 3, spots: spots),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Experience'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add suggestion'));
      await tester.pumpAndSettle();
      expect(find.text('Add a title or link a find'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Title (optional when a find is linked)'), 'Sunset kayak');
      await tester.tap(find.text('Evening'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add suggestion'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!['type'], 'experience');
      expect(saved!['title'], 'Sunset kayak');
      expect(saved!['timeOfDay'], 'Evening');
      expect(saved!['fromDay'], 0);
    });
  });
}
