import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/export.dart';

/// Small private files on this phone: trips to read without a connection, and
/// what still has to be sent. Emptied on sign-out.
abstract class PrivateBox {
  /// Null: not there, or it cannot be read any more.
  Future<Uint8List?> read(String name);
  Future<void> write(String name, Uint8List bytes);
  Future<void> remove(String name);
  Future<void> clear();
}

extension PrivateJson on PrivateBox {
  Future<Object?> readJson(String name) async {
    final bytes = await read(name);
    if (bytes == null) return null;
    try {
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      return null;
    }
  }

  Future<void> writeJson(String name, Object? value) =>
      write(name, utf8.encode(jsonEncode(value)));
}

/// Until the app closes. For the web and for tests; `main` puts the real one
/// in place on a phone.
class MemoryBox implements PrivateBox {
  final files = <String, Uint8List>{};
  @override
  Future<Uint8List?> read(String name) async => files[name];
  @override
  Future<void> write(String name, Uint8List bytes) async => files[name] = bytes;
  @override
  Future<void> remove(String name) async => files.remove(name);
  @override
  Future<void> clear() async => files.clear();
}

/// Which trips somebody asked to keep. See `trip_save.dart`.
const savedTripsFile = 'offline-trips';

final privateBoxProvider = Provider<PrivateBox>((_) => MemoryBox());

/// Files sealed with a key that stays in the phone's own key store.
class SealedBox implements PrivateBox {
  SealedBox(this._dir, this._key);
  final Directory _dir;
  final Uint8List _key;

  static const _keyName = 'th_box_key';

  /// Trips nobody opened for this long are not kept.
  static const _keep = Duration(days: 60);

  static Future<PrivateBox> open(FlutterSecureStorage storage) async {
    try {
      final root = await getApplicationSupportDirectory();
      final dir = await Directory('${root.path}/box').create(recursive: true);
      final saved = await storage.read(key: _keyName);
      final Uint8List key;
      if (saved == null || saved.isEmpty) {
        key = _random(32);
        await storage.write(key: _keyName, value: base64Encode(key));
      } else {
        key = base64Decode(saved);
      }
      final box = SealedBox(dir, key);
      unawaited(box.prune());
      return box;
    } catch (_) {
      // The app works without it, only not offline.
      return MemoryBox();
    }
  }

  /// One write at a time, so the last one asked for is the one that stays.
  Future<void> _last = Future.value();
  Future<T> _inTurn<T>(Future<T> Function() job) {
    final done = _last.then((_) => job());
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }

  File _file(String name) => File(
    '${_dir.path}/${base64Url.encode(utf8.encode(name)).replaceAll('=', '')}',
  );

  @override
  Future<Uint8List?> read(String name) => _inTurn(() async {
    try {
      final file = _file(name);
      if (!await file.exists()) return null;
      return await compute(_openSealed, (_key, await file.readAsBytes()));
    } catch (_) {
      return null;
    }
  });

  @override
  Future<void> write(String name, Uint8List bytes) => _inTurn(() async {
    final sealed = await compute(_seal, (_key, bytes));
    // Never half a file, also when the phone switches off here.
    final next = File('${_file(name).path}.new');
    await next.writeAsBytes(sealed, flush: true);
    await next.rename(_file(name).path);
  });

  @override
  Future<void> remove(String name) => _inTurn(() async {
    final file = _file(name);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<void> clear() => _inTurn(() async {
    await for (final f in _dir.list()) {
      if (f is File) await f.delete();
    }
  });

  /// Only saved copies: what still has to be sent is never thrown away.
  Future<void> prune([DateTime? now]) => _inTurn(() async {
    try {
      final old = (now ?? DateTime.now()).subtract(_keep);
      final copies = base64Url.encode(utf8.encode('/pl')).replaceAll('=', '');
      final wanted = <String>{};
      final index = _file(savedTripsFile);
      if (await index.exists()) {
        final list = jsonDecode(
          utf8.decode(
            await compute(_openSealed, (_key, await index.readAsBytes())),
          ),
        );
        for (final id in list is Map ? list.keys : const <Object?>[]) {
          for (final page in ['', '/packing', '/journal']) {
            wanted.add(_file('/plans/$id$page').uri.pathSegments.last);
          }
        }
      }
      await for (final f in _dir.list()) {
        if (f is! File) continue;
        final name = f.uri.pathSegments.last;
        if (!name.startsWith(copies) || wanted.contains(name)) continue;
        if ((await f.lastModified()).isBefore(old)) await f.delete();
      }
    } catch (_) {
      // Next time.
    }
  });
}

Uint8List _random(int n) {
  final r = Random.secure();
  return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
}

GCMBlockCipher _cipher(bool seal, Uint8List key, Uint8List nonce) =>
    GCMBlockCipher(AESEngine())
      ..init(seal, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));

Uint8List _seal((Uint8List, Uint8List) a) {
  final nonce = _random(12);
  final out = _cipher(true, a.$1, nonce).process(a.$2);
  return Uint8List(12 + out.length)
    ..setAll(0, nonce)
    ..setAll(12, out);
}

Uint8List _openSealed((Uint8List, Uint8List) a) => _cipher(
  false,
  a.$1,
  Uint8List.sublistView(a.$2, 0, 12),
).process(Uint8List.sublistView(a.$2, 12));
