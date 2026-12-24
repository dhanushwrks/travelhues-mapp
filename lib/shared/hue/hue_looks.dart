import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'hue_kit.dart';

/// Light, dark, or as the phone is set.
enum Looks {
  auto('Auto'),
  light('Light'),
  dark('Dark');

  const Looks(this.label);
  final String label;

  bool isDark(Brightness phone) => switch (this) {
    auto => phone == Brightness.dark,
    light => false,
    dark => true,
  };
}

/// Where the choice is kept. It belongs to the phone, not to the account, so
/// signing out leaves it alone.
abstract class LooksStore {
  Future<Looks> read();
  Future<void> write(Looks looks);
}

class PhoneLooksStore implements LooksStore {
  const PhoneLooksStore();
  static const _storage = FlutterSecureStorage();
  static const _key = 'th_looks';

  @override
  Future<Looks> read() async {
    try {
      final saved = await _storage.read(key: _key);
      return Looks.values.asNameMap()[saved] ?? Looks.auto;
    } catch (_) {
      return Looks.auto;
    }
  }

  @override
  Future<void> write(Looks looks) async {
    try {
      await _storage.write(key: _key, value: looks.name);
    } catch (_) {
      // It still holds until the app is closed.
    }
  }
}

final looksStoreProvider = Provider<LooksStore>((_) => const PhoneLooksStore());

/// What `main` read before the first page, so nothing flashes in the wrong look.
final savedLooksProvider = Provider<Looks>((_) => Looks.auto);

class LooksController extends Notifier<Looks> {
  @override
  Looks build() => ref.watch(savedLooksProvider);

  void choose(Looks looks) {
    if (looks == state) return;
    state = looks;
    ref.read(looksStoreProvider).write(looks);
  }
}

final looksProvider = NotifierProvider<LooksController, Looks>(
  LooksController.new,
);

/// Sets [Hue.dark] and draws everything below again when it changes. Pages keep
/// their place and what was typed: nothing is built anew, only drawn anew.
class HueLooks extends ConsumerStatefulWidget {
  const HueLooks({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  ConsumerState<HueLooks> createState() => _HueLooksState();
}

class _HueLooksState extends ConsumerState<HueLooks>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Hue.dark = _dark;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _dark => ref
      .read(looksProvider)
      .isDark(WidgetsBinding.instance.platformDispatcher.platformBrightness);

  @override
  void didChangePlatformBrightness() => _apply();

  void _apply() {
    if (!mounted || Hue.dark == _dark) return;
    setState(() => Hue.dark = _dark);
    // The colours are not inherited, so also const parts have to be told.
    void again(Element e) {
      e.markNeedsBuild();
      e.visitChildren(again);
    }

    (context as Element).visitChildren(again);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(looksProvider, (_, _) => _apply());
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Hue.bars,
      child: widget.builder(context),
    );
  }
}
