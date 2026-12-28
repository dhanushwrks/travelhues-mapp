import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/invite_by_email.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/share_trip_sheet.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';

class _Planner extends PlannerRepository {
  _Planner({this.role = 'owner'}) : super(Dio());
  final String role;
  final asked = <(List<String>, String)>[];
  Map<String, (String, String)> answers = {};
  Object? error;
  Completer<void>? wait;
  String code = '';

  PlanView get _view => PlanView.fromJson({
    'id': 'p1',
    'title': 'Thailand and Vietnam',
    'share': {
      'role': role,
      'people': [
        {'id': 'u1', 'name': 'Asha', 'role': 'owner', 'you': role == 'owner'},
        {'id': 'u2', 'name': 'Riya', 'role': 'editor', 'you': role != 'owner'},
      ],
      'invite': code.isEmpty ? null : {'code': code, 'role': 'editor'},
    },
  });

  @override
  Future<PlanView> plan(String id) async => _view;

  @override
  Future<({PlanView plan, List<EmailInvite> results})> inviteByEmail(
    String id,
    List<String> emails,
    String role,
  ) async {
    asked.add((emails, role));
    await wait?.future;
    if (error != null) throw error!;
    code = 'ABCD2345';
    return (
      plan: _view,
      results: [
        for (final e in emails)
          EmailInvite(
            e,
            answers[e]?.$1 ?? 'sent',
            answers[e]?.$2 ?? 'Invite sent',
          ),
      ],
    );
  }
}

Future<void> _open(WidgetTester tester, _Planner planner) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [plannerRepositoryProvider.overrideWithValue(planner)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showShareTrip(context, 'p1'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder _remove(String email) => find.byTooltip('Remove $email');
final _send = find.widgetWithText(HueButton, 'Send');

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('addresses are found in lists, lines and copied contacts', () {
    expect(emailsIn('a@x.com, b@x.com;c@x.com\nd@x.com'), [
      'a@x.com',
      'b@x.com',
      'c@x.com',
      'd@x.com',
    ]);
    expect(emailsIn('Priya Sen <Priya@Example.com>, kiran@example.com'), [
      'priya@example.com',
      'kiran@example.com',
    ]);
    expect(emailsIn('priya@example'), ['priya@example']);
    expect(isEmail('priya@example'), isFalse);
    expect(isEmail('priya+trip@mail.example.co.in'), isTrue);
  });

  testWidgets('typed and pasted addresses become chips, then go out', (
    tester,
  ) async {
    final planner = _Planner()..wait = Completer();
    await _open(tester, planner);
    expect(tester.widget<HueButton>(_send).onPressed, isNull);
    expect(find.text('Share the link'), findsOneWidget);

    await tester.tap(find.text('Can only look'));
    await tester.enterText(
      find.byType(TextField),
      'priya@example.com\nkiran@example.com',
    );
    await tester.pump();
    expect(_remove('priya@example.com'), findsOneWidget);
    expect(_remove('kiran@example.com'), findsOneWidget);
    await tester.tap(_remove('kiran@example.com'));
    await tester.pump();

    // What is still being typed goes too, and the same one only once.
    await tester.enterText(find.byType(TextField), 'm');
    await tester.enterText(find.byType(TextField), 'me');
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: 'meera@example.co'),
    );
    await tester.pump();
    await tester.tap(_send);
    await tester.pump(const Duration(milliseconds: 300));
    expect(planner.asked.single.$1, ['priya@example.com', 'meera@example.co']);
    expect(planner.asked.single.$2, 'viewer');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: _remove('priya@example.com'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    planner.wait!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Invite sent'), findsNWidgets(2));
    expect(_remove('priya@example.com'), findsNothing);
    expect(find.text('ABCD2345'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a comma ends an address; a wrong one is not sent', (
    tester,
  ) async {
    final planner = _Planner();
    await _open(tester, planner);
    const typed = 'priya@example,';
    for (var i = 1; i <= typed.length; i++) {
      await tester.enterText(find.byType(TextField), typed.substring(0, i));
    }
    await tester.pump();
    expect(_remove('priya@example'), findsOneWidget);
    expect(find.textContaining('is not an email address'), findsOneWidget);
    await tester.tap(_send);
    await tester.pump();
    expect(planner.asked, isEmpty);

    await tester.tap(find.text('priya@example'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'priya@example',
    );
    await tester.enterText(find.byType(TextField), 'priya@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(planner.asked.single.$1, ['priya@example.com']);
  });

  testWidgets('what failed stays to be sent again', (tester) async {
    final planner = _Planner()
      ..answers = {
        'kiran@example.com': ('failed', 'Check this address'),
        'riya@example.com': ('member', 'Already on this trip'),
      };
    await _open(tester, planner);
    await tester.enterText(
      find.byType(TextField),
      'priya@example.com kiran@example.com riya@example.com',
    );
    await tester.pump();
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(find.text('Already on this trip'), findsOneWidget);
    expect(find.text('kiran@example.com: Check this address'), findsOneWidget);
    expect(_remove('kiran@example.com'), findsOneWidget);
    expect(_remove('priya@example.com'), findsNothing);

    planner.error = DioException(
      requestOptions: RequestOptions(),
      response: Response(
        requestOptions: RequestOptions(),
        data: {'message': 'We cannot send emails yet. Share the link instead'},
      ),
    );
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(
      find.text('We cannot send emails yet. Share the link instead'),
      findsOneWidget,
    );
    expect(_remove('kiran@example.com'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('eleven are too many at once', (tester) async {
    final planner = _Planner();
    await _open(tester, planner);
    await tester.enterText(
      find.byType(TextField),
      [for (var i = 0; i < 11; i++) 'p$i@example.com'].join(', '),
    );
    await tester.pump();
    await tester.ensureVisible(_send);
    await tester.tap(_send);
    await tester.pump();
    expect(find.textContaining('Remove 1 to send'), findsOneWidget);
    expect(planner.asked, isEmpty);
  });

  testWidgets('only the owner can invite', (tester) async {
    await _open(tester, _Planner(role: 'editor'));
    expect(find.text('ON THIS TRIP'), findsOneWidget);
    expect(find.byType(InviteByEmail), findsNothing);
  });
}
