import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/places/place_page_models.dart'
    show flagOf;
import 'package:travelhues_mapp/features/planner/attachments.dart';
import 'package:travelhues_mapp/features/planner/before_you_go.dart';
import 'package:travelhues_mapp/features/planner/plan_extras.dart'
    show checkDates;
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/say_it.dart'
    show phrasebook, voices;
import 'package:travelhues_mapp/features/planner/travelers.dart';
import 'package:travelhues_mapp/features/planner/visas.dart' show visaNote;
import 'package:travelhues_mapp/features/account/account_screen.dart'
    show meProvider;
import 'package:travelhues_mapp/features/onboarding/waitlist_screen.dart'
    show allCountriesProvider;
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';
import 'package:travelhues_mapp/shared/hue/hue_pickers.dart';

Map<String, dynamic> _check(String key, String title, [Map? more]) => {
  'id': key,
  'key': key,
  'title': title,
  'sub': 'About $title',
  'done': false,
  ...?more?.cast<String, dynamic>(),
};

/// Keeps the list in memory, the way the server answers.
class _Planner extends PlannerRepository {
  _Planner({this.canEdit = true}) : super(Dio());
  final bool canEdit;

  final people = <TravelerProfile>[
    const TravelerProfile(
      id: 't1',
      name: 'Asha',
      passportCountry: 'IN',
      passportExpiry: '2034-03-12',
      isMe: true,
    ),
    const TravelerProfile(
      id: 't2',
      name: 'Ravi',
      passportCountry: 'IN',
      passportExpiry: '2027-05-01',
    ),
  ];
  List<String> going = ['t1'];

  late final checks = <String, Map<String, dynamic>>{
    'visa': _check('visa', 'Get your e-visa', {
      'attach': canEdit ? 'Visa or e-visa' : '',
    }),
    'passport': _check('passport', 'Passport valid for 6 months'),
    'flights': _check('flights', 'Book your flights', {
      'partnersTitle': 'Book now',
      'partners': [
        {
          'partner': 'Skyscanner',
          'note': 'Compare fares',
          'go': {'partner': 'skyscanner'},
        },
      ],
    }),
    'stay': _check('stay', 'First night booked', {'done': true, 'auto': true}),
    'esim': _check('esim', 'Data on your phone', {
      'optional': true,
      'choices': [
        {'key': 'esim', 'label': 'Get an eSIM', 'sub': 'Ready on landing'},
        {'key': 'airport', 'label': 'Buy a SIM there', 'sub': 'At arrivals'},
      ],
    }),
  };

  PlanView get view => PlanView.fromJson({
    'id': 'p1',
    'title': 'Malaysia',
    'destination': 'Malaysia',
    'startDate': '2027-03-06',
    'share': {
      'role': canEdit ? 'owner' : 'viewer',
      'people': [],
      'invite': null,
    },
    'days': [],
    'checks': [
      for (final c in checks.values)
        if (c['key'] == 'passport' && canEdit)
          {
            ...c,
            'passports': {
              'neededUntil': '2027-09-06',
              'people': 2,
              'lines': [
                for (final t in people)
                  if (going.contains(t.id))
                    {
                      'id': t.id,
                      'name': t.name,
                      'mine': true,
                      'passportExpiry': t.passportExpiry,
                      'state': t.passportExpiry.isEmpty
                          ? 'missing'
                          : t.passportExpiry.compareTo('2027-09-06') >= 0
                          ? 'ok'
                          : 'renew',
                    },
              ],
            },
          }
        else
          c,
    ],
  });

  @override
  Future<PlanView> plan(String id) async => view;

  @override
  Future<PlanView> setCheck(String id, String checkId, bool done) async {
    checks[checkId]!['done'] = done;
    return view;
  }

  @override
  Future<PlanView> chooseCheck(String id, String checkId, String choice) async {
    checks[checkId]!
      ..['choice'] = choice
      ..['done'] = choice.isNotEmpty;
    return view;
  }

  bool refuse = false;

  @override
  Future<PlanView> addLink(
    String id,
    String at,
    String url,
    String label,
  ) async {
    if (refuse) {
      throw DioException(
        requestOptions: RequestOptions(),
        response: Response(
          requestOptions: RequestOptions(),
          statusCode: 400,
          data: {'message': 'Keep up to 8 here.'},
        ),
      );
    }
    checks[at.split('/').last]!
      ..['savedLinks'] = [
        {'id': 'l1', 'url': url, 'label': label.isEmpty ? 'Link' : label},
      ]
      ..['done'] = true;
    return view;
  }

  @override
  Future<PlanView> removeLink(String id, String at, String linkId) async {
    checks[at.split('/').last]!['savedLinks'] = [];
    return view;
  }

  @override
  Future<PlanView> setTravelers(String id, List<String> ids) async {
    going = ids;
    return view;
  }

  @override
  Future<List<TravelerProfile>> travelers() async => [...people];

  @override
  Future<String> saveTraveler(TravelerProfile t) async {
    final id = t.id.isEmpty ? 't${people.length + 1}' : t.id;
    people.removeWhere((p) => p.id == id);
    people.add(
      TravelerProfile(
        id: id,
        name: t.name,
        passportCountry: t.passportCountry,
        passportExpiry: t.passportExpiry,
        isMe: t.isMe,
        visas: t.visas,
      ),
    );
    return id;
  }

  @override
  Future<void> removeTraveler(String id) async =>
      people.removeWhere((p) => p.id == id);
}

class _People extends Fake implements PeopleRepository {
  final changed = <Map<String, dynamic>>[];

  @override
  Future<Person> updateMe(Map<String, dynamic> patch) async {
    changed.add(patch);
    return Person.fromJson(const {});
  }
}

class _Tab extends ConsumerWidget {
  const _Tab(this.booked);
  final List<String> booked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planProvider('p1')).asData?.value;
    return Scaffold(
      body: plan == null
          ? const SizedBox()
          : SingleChildScrollView(
              child: BeforeYouGo(plan: plan, onBooked: booked.add),
            ),
    );
  }
}

Future<List<String>> _open(
  WidgetTester tester,
  _Planner planner, [
  Widget? child,
]) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final booked = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(planner),
        peopleRepositoryProvider.overrideWithValue(_People()),
        meProvider.overrideWith((ref) async => null),
        allCountriesProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(home: child ?? _Tab(booked)),
    ),
  );
  await _settle(tester);
  return booked;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump();
  await tester.tap(what);
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('counts what is done, and keeps the good-to-have apart', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, planner);
    expect(find.text('1 of 4 done'), findsOneWidget);
    expect(find.text('Good to have'), findsOneWidget);

    // The trip itself settles this one: its tick only opens it.
    await _tap(tester, find.byTooltip('First night booked: done'));
    expect(planner.checks['stay']!['done'], isTrue);
    expect(find.text('Mark as not done'), findsNothing);
    await _tap(tester, find.text('Close'));

    await _tap(tester, find.byTooltip('Mark as done: Get your e-visa'));
    expect(find.text('2 of 4 done'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    expect(find.text('1 of 4 done'), findsOneWidget);
  });

  testWidgets('the visa keeps a link, and that settles it', (tester) async {
    final planner = _Planner();
    await _open(tester, planner);
    await _tap(tester, find.text('Get your e-visa'));
    expect(find.text('VISA OR E-VISA'), findsOneWidget);
    expect(find.text('PDF or photo'), findsOneWidget);

    await _tap(tester, find.text('Add a link'));
    await tester.enterText(find.byType(TextField).first, 'not a link');
    await _tap(tester, find.text('Save the link'));
    expect(find.textContaining('starts with https'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'malaysiavisa.imi.gov.my/my-visa',
    );
    await tester.enterText(find.byType(TextField).last, 'My eVISA');
    await _tap(tester, find.text('Save the link'));
    expect(find.text('My eVISA'), findsOneWidget);
    expect(find.text('malaysiavisa.imi.gov.my'), findsOneWidget);
    expect(find.text('Mark as not done'), findsOneWidget);

    // One stray tap must not delete it.
    await _tap(tester, find.byTooltip('Remove My eVISA'));
    await _tap(tester, find.text('Keep'));
    expect(find.text('My eVISA'), findsOneWidget);
    await _tap(tester, find.byTooltip('Remove My eVISA'));
    await _tap(tester, find.text('Remove'));
    expect(find.text('My eVISA'), findsNothing);
  });

  testWidgets('a link that is refused says why, in the sheet', (tester) async {
    final planner = _Planner()..refuse = true;
    await _open(tester, planner);
    await _tap(tester, find.text('Get your e-visa'));
    await _tap(tester, find.text('Add a link'));
    await tester.enterText(find.byType(TextField).first, 'https://a.example');
    await _tap(tester, find.text('Save the link'));
    expect(find.text('Keep up to 8 here.'), findsOneWidget);
  });

  testWidgets('a choice settles the line, and a second tap opens it again', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, planner);
    await _tap(tester, find.text('Data on your phone'));
    await _tap(tester, find.text('Buy a SIM there'));
    expect(planner.checks['esim']!['choice'], 'airport');
    expect(find.text('Mark as not done'), findsOneWidget);
    await _tap(tester, find.text('Buy a SIM there').last);
    expect(planner.checks['esim']!['choice'], '');
  });

  testWidgets('flights: book now, or say it is booked', (tester) async {
    final booked = await _open(tester, _Planner());
    await _tap(tester, find.text('Book your flights'));
    expect(find.text('BOOK NOW'), findsOneWidget);
    expect(find.text('Skyscanner'), findsOneWidget);
    await _tap(tester, find.text('I booked it: add it to my trip'));
    expect(booked, ['Flight']);
  });

  testWidgets('passports: who is going, and whose runs out too soon', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, planner);
    await _tap(tester, find.text('Passport valid for 6 months'));
    expect(find.textContaining('6 September 2027'), findsOneWidget);
    expect(find.text('Valid until 12 March 2034'), findsOneWidget);
    expect(find.text('Not on this trip'), findsOneWidget);

    await _tap(tester, find.byType(Checkbox).last);
    expect(planner.going, ['t1', 't2']);
    expect(find.textContaining('Runs out 1 May 2027'), findsOneWidget);
    // It cannot be ticked away.
    final done = tester.widget<HueButton>(
      find.widgetWithText(HueButton, 'Mark as done'),
    );
    expect(done.onPressed, isNull);

    await _tap(tester, find.byType(Checkbox).last);
    expect(planner.going, ['t1']);
    // The last one stays: someone has to be going.
    await _tap(tester, find.byType(Checkbox).first);
    expect(planner.going, ['t1']);
  });

  testWidgets('visa help up front, and the apps to download', (tester) async {
    final repo = _Planner();
    repo.checks['visa']!.addAll({
      'partnersTitle': 'Get visa support',
      'partners': [
        {
          'partner': 'Atlys',
          'note': 'They apply for you, for a fee',
          'affiliate': false,
          'go': {'partner': 'atlys'},
        },
      ],
    });
    repo.checks['apps'] = _check('apps', 'Apps to download', {
      'optional': true,
      'apps': [
        {
          'name': 'Papago',
          'why': 'Translates Korean',
          'android': 'https://play.google.com/store/apps/details?id=a.b',
          'ios': '',
        },
        {
          'name': 'Only on iPhone',
          'why': 'x',
          'android': '',
          'ios': 'https://apps.apple.com/app/id1',
        },
      ],
    });
    await _open(tester, repo);
    expect(find.text('GET VISA SUPPORT'), findsOneWidget);
    expect(find.text('Atlys'), findsOneWidget);
    // Not a partner that pays us: no commission line.
    expect(find.textContaining('commission'), findsNothing);
    expect(find.text('Apps to download'), findsOneWidget);
    expect(find.text('Papago'), findsOneWidget);
    expect(find.text('Only on iPhone'), findsNothing);
    await tester.ensureVisible(find.text('I have these'));
    await tester.tap(find.text('I have these'));
    await tester.pumpAndSettle();
    expect(find.text('Papago'), findsNothing);
    expect(find.text('You have the apps: Papago'), findsOneWidget);
  });

  testWidgets('a visa they hold: added from the trip, and shown with them', (
    tester,
  ) async {
    final planner = _Planner();
    planner.checks['visa']!['visas'] = {
      'country': 'MY',
      'people': 2,
      'lines': [
        {'id': 't1', 'name': 'Asha', 'mine': true, 'state': 'none'},
        {'id': 'x9', 'name': 'Meera', 'mine': false, 'state': 'ok'},
      ],
    };
    await _open(tester, planner);
    await _tap(tester, find.text('Get your e-visa'));
    expect(find.text('ALREADY HAVE A VISA?'), findsOneWidget);
    expect(find.text('Visa fine for this trip'), findsOneWidget);
    await _tap(tester, find.text('No visa saved'));
    // The country of the trip is filled in; the last day is asked for.
    await _tap(tester, find.text('Add the visa'));
    expect(find.text('Add the last day on the visa'), findsOneWidget);
    await _tap(tester, find.text('Many entries'));
    await _tap(tester, find.text('Valid until'));
    await _tap(tester, find.textContaining('Set '));
    await _tap(tester, find.text('Add the visa'));
    final visa = planner.people.firstWhere((p) => p.id == 't1').visas.single;
    expect((visa.country, visa.many, visa.from), ('MY', true, ''));

    await tester.pumpWidget(const SizedBox());
    await _open(tester, planner, const TravelersScreen());
    expect(find.text('Visa: MY'), findsOneWidget);
    await _tap(tester, find.text('Asha (you)'));
    await _tap(tester, find.byTooltip('Remove the MY visa'));
    await _tap(tester, find.text('Save'));
    expect(planner.people.firstWhere((p) => p.id == 't1').visas, isEmpty);
  });

  test('a visa says when it ended, and when it has not started', () {
    final day = DateTime(2027, 3, 1);
    const old = HeldVisa(country: 'JP', until: '2027-02-28');
    expect(visaNote(old, day), (text: 'Ended 28 February 2027', warn: true));
    const later = HeldVisa(country: 'JP', from: '2027-04-01', until: '2027-06-30', many: true);
    expect(visaNote(later, day).text, '1 April 2027 to 30 June 2027, many entries');
    expect(visaNote(const HeldVisa(country: 'JP', until: '2027-03-01'), day).warn, isFalse);
  });

  testWidgets('people who can only look see no buttons', (tester) async {
    await _open(tester, _Planner(canEdit: false));
    await _tap(tester, find.text('Get your e-visa'));
    expect(find.text('Mark as done'), findsNothing);
    expect(find.text('Add a link'), findsNothing);
  });

  testWidgets('a traveller is added with a date on wheels, then removed', (
    tester,
  ) async {
    final planner = _Planner()..people.clear();
    await _open(tester, planner, const TravelersScreen());
    await _tap(tester, find.text('Add yourself'));
    await _tap(tester, find.text('Save'));
    expect(find.text('Add a name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Asha');
    await _tap(tester, find.text('Passport expiry date'));
    await _tap(tester, find.textContaining('Set 1 '));
    await _tap(tester, find.text('Save'));
    expect(find.text('Asha (you)'), findsOneWidget);
    expect(planner.people.single.passportCountry, 'IN');
    expect(
      DateTime.parse(planner.people.single.passportExpiry).year,
      DateTime.now().year + 5,
    );

    await _tap(tester, find.text('Asha (you)'));
    await _tap(tester, find.text('Remove this traveller'));
    await _tap(tester, find.text('Remove'));
    expect(planner.people, isEmpty);
    expect(find.text('Add yourself'), findsOneWidget);
  });

  testWidgets('31 February is the last day of February', (tester) async {
    DateTime? picked;
    await _open(
      tester,
      _Planner(),
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked = await showHueFarDate(
            context,
            title: 'Expiry',
            value: DateTime(2031, 1, 31),
            firstYear: 2026,
            lastYear: 2041,
          ),
          child: const Text('go'),
        ),
      ),
    );
    await _tap(tester, find.text('go'));
    await tester.drag(find.text('January'), const Offset(0, -48));
    await _settle(tester);
    await _tap(tester, find.text('Set 28 February 2031'));
    expect(picked, DateTime(2031, 2, 28));
  });

  test('links are cleaned, and only https ones are kept', () {
    expect(cleanLink(' example.com/a '), 'https://example.com/a');
    expect(cleanLink('https://example.com/a?b=1'), 'https://example.com/a?b=1');
    expect(cleanLink('http://example.com'), isNull);
    expect(cleanLink('javascript:alert(1)'), isNull);
    expect(cleanLink('my policy'), isNull);
    expect(cleanLink(''), isNull);
  });

  test('dates say what matters today', () {
    final c = PlanCheck.fromJson({
      ..._check('visa', 'eVISA'),
      'opensOn': '2027-01-05',
      'dueOn': '2027-01-20',
    });
    expect(checkDates(c, DateTime(2026, 12, 22)), 'Do it 5 Jan to 20 Jan');
    expect(checkDates(c, DateTime(2027, 1, 10)), 'By 20 Jan');
    expect(checkDates(c, DateTime(2027, 1, 20)), 'By 20 Jan');
    expect(checkDates(c, DateTime(2027, 1, 21)), 'Do this now');
  });

  test('a passport is flagged before it becomes a problem', () {
    final today = DateTime(2026, 12, 22);
    expect(passportNote('', today).warn, isTrue);
    expect(passportNote('2026-12-01', today).text, startsWith('Expired'));
    expect(passportNote('2027-06-01', today).warn, isTrue);
    expect(passportNote('2031-06-01', today).warn, isFalse);
  });

  test('new places get their own cover', () {
    expect(StockArt.forPlace('Kuala Lumpur, Malaysia'), 'malaysia');
    expect(StockArt.forPlace('Indonesia'), 'bali');
    expect(StockArt.forPlace('Krabi, Thailand'), isNot('malaysia'));
    for (final (place, art, language) in [
      ('China', 'china', 'Mandarin'),
      ('Georgia', 'georgia', 'Georgian'),
      ('Armenia', 'armenia', 'Armenian'),
      ('Azerbaijan', 'azerbaijan', 'Azerbaijani'),
      ('Sri Lanka', 'srilanka', 'Sinhala'),
      // The north and east speak Tamil.
      ('Sri Lanka', 'srilanka', 'Tamil'),
    ]) {
      expect(StockArt.forPlace(place), art);
      expect(File('assets/stock/$art.svg').existsSync(), isTrue);
      expect(flagOf(place), isNotEmpty);
      expect(entryCountries, contains(place));
      expect(phrasebook[language]!.words, hasLength(6));
      expect(voices[language], isNotEmpty);
    }
    expect(StockArt.guess('Chinatown'), isNull);
  });
}
