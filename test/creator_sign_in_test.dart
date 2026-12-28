import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';

Map<String, dynamic> _answer(String role) => {
  'accessToken': 'a',
  'refreshToken': 'r',
  'user': {'role': role, 'username': 'maya', 'displayName': 'Maya'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Session?> afterRestart() {
    final app = ProviderContainer();
    addTearDown(app.dispose);
    return app.read(sessionProvider.future);
  }

  test('a creator starts as a traveller, and the side is kept', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final app = ProviderContainer();
    addTearDown(app.dispose);
    await app.read(sessionProvider.future);
    final came = await app
        .read(authRepositoryProvider)
        .persistAuthPayload(_answer('tcc'));
    expect(came.role, SessionRole.traveler);
    expect(came.isCreator, isTrue);

    final control = app.read(sessionProvider.notifier);
    await control.openSide(SessionRole.tcc);
    expect((await afterRestart())!.role, SessionRole.tcc);
    await control.openSide(SessionRole.traveler);
    final again = (await afterRestart())!;
    expect(again.role, SessionRole.traveler);
    expect(again.isCreator, isTrue);
    expect(again.token, 'a');

    // Someone else on the same phone does not become a creator.
    await control.clear();
    final next = await app
        .read(authRepositoryProvider)
        .persistAuthPayload(_answer('traveler'));
    expect(next.isCreator, isFalse);
    expect((await afterRestart())!.isCreator, isFalse);
  });

  test('a creator who was signed in before the update stays one', () async {
    FlutterSecureStorage.setMockInitialValues({
      'th_access': 'a',
      'th_role': 'tcc',
      'th_username': 'maya',
      'th_name': 'Maya',
    });
    final session = (await afterRestart())!;
    expect(session.role, SessionRole.tcc);
    expect(session.isCreator, isTrue);
  });
}
