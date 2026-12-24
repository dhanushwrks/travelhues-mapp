import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/auth/social_sign_in.dart';

void main() {
  test('leaving from the creator page only lets a creator account in', () async {
    final box = ProviderContainer();
    addTearDown(box.dispose);
    final auth = box.read(authRepositoryProvider);
    Future<void> leave({required bool creator}) async {
      // No browser in a test: what they asked for is noted before it opens.
      try {
        await auth.signInWith(SocialAccount.google, creator: creator);
      } catch (_) {}
    }

    await leave(creator: true);
    expect(auth.notTheCreator({'provider': 'google'}), isTrue);
    // Asked once per try.
    expect(auth.notTheCreator({'provider': 'google'}), isFalse);
    await leave(creator: true);
    expect(auth.notTheCreator({'role': 'tcc'}), isFalse);
    await leave(creator: false);
    expect(auth.notTheCreator({}), isFalse);
  });
}
