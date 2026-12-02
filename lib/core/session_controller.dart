import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session.dart';

const _kAccess = 'th_access';
const _kRefresh = 'th_refresh';
const _kRole = 'th_role';
const _kUsername = 'th_username';
const _kName = 'th_name';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(aOptions: AndroidOptions());
});

final sessionProvider =
    AsyncNotifierProvider<SessionController, Session?>(SessionController.new);

class SessionController extends AsyncNotifier<Session?> {
  FlutterSecureStorage get _storage => ref.read(secureStorageProvider);

  @override
  Future<Session?> build() => _restore();

  Future<Session?> _restore() async {
    final token = await _storage.read(key: _kAccess);
    if (token == null || token.isEmpty) return null;
    return Session(
      token: token,
      refreshToken: await _storage.read(key: _kRefresh) ?? '',
      role: sessionRoleFromString(await _storage.read(key: _kRole)),
      username: await _storage.read(key: _kUsername) ?? '',
      displayName: Uri.decodeComponent(await _storage.read(key: _kName) ?? ''),
    );
  }

  Future<void> save({
    required String accessToken,
    required SessionRole role,
    required String username,
    required String displayName,
    String refreshToken = '',
  }) async {
    final keptRefresh = refreshToken.isNotEmpty
        ? refreshToken
        : (state.value?.refreshToken ?? await _storage.read(key: _kRefresh) ?? '');
    await _storage.write(key: _kAccess, value: accessToken);
    await _storage.write(key: _kRefresh, value: keptRefresh);
    await _storage.write(key: _kRole, value: sessionRoleToString(role));
    await _storage.write(key: _kUsername, value: username);
    await _storage.write(
      key: _kName,
      value: Uri.encodeComponent(displayName),
    );
    state = AsyncData(
      Session(
        token: accessToken,
        refreshToken: keptRefresh,
        role: role,
        username: username,
        displayName: displayName,
      ),
    );
  }

  Future<void> clear() async {
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
    await _storage.delete(key: _kRole);
    await _storage.delete(key: _kUsername);
    await _storage.delete(key: _kName);
    state = const AsyncData(null);
  }
}
