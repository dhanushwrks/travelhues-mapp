import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../creators/creator_profile_screen.dart' show profileProvider;
import '../onboarding/onboarding_kit.dart';
import '../onboarding/waitlist_screen.dart' show allCountriesProvider;
import 'account_kit.dart';
import 'account_screen.dart' show meProvider;

/// Asks where someone has been and saves it. [also] is ticked already, for them
/// to confirm. True when something was saved.
Future<bool> pickVisited(
  BuildContext context,
  WidgetRef ref,
  Person person, {
  Set<String> also = const {},
}) async {
  try {
    // Waits for the list, or tries it again, instead of ignoring the tap.
    if (ref.read(allCountriesProvider).hasError) {
      ref.invalidate(allCountriesProvider);
    }
    final countries = await ref.read(allCountriesProvider.future);
    if (!context.mounted) return false;
    final picked = await showCountrySheet(
      context,
      countries: countries,
      selected: {
        for (final code in person.countriesTraveled) code.toUpperCase(),
        ...also,
      },
      multi: true,
    );
    if (picked == null) return false;
    await ref.read(peopleRepositoryProvider).updateMe({
      'countriesTraveled': picked,
    });
    if (!context.mounted) return true;
    ref.invalidate(meProvider);
    ref.invalidate(profileProvider(person.username));
    hueToast(context, 'Countries saved');
    return true;
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
    return false;
  }
}

/// Asks what someone travels for and saves it. True when it was saved.
Future<bool> pickInterests(BuildContext context, Person person) async =>
    await showHueSheet<bool>(
      context,
      title: person.isCreator ? 'How you explore' : 'What you go for',
      sub: person.isCreator
          ? 'Shown on your page, up to twelve'
          : 'New trips lean towards these',
      builder: (_, _) => _Interests(person: person),
    ) ??
    false;

class _Interests extends ConsumerStatefulWidget {
  const _Interests({required this.person});
  final Person person;

  @override
  ConsumerState<_Interests> createState() => _InterestsState();
}

class _InterestsState extends ConsumerState<_Interests> {
  late var _picked = [...widget.person.hobbies];
  bool _busy = false;
  String _error = '';

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final navigator = Navigator.of(context);
    try {
      await ref.read(peopleRepositoryProvider).updateMe({'hobbies': _picked});
      if (!mounted) return;
      ref.invalidate(meProvider);
      ref.invalidate(profileProvider(widget.person.username));
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = hueError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HobbyChips(value: _picked, onChanged: (v) => setState(() => _picked = v)),
      const SizedBox(height: 18),
      HueProblem(_error),
      HueButton('Save', busy: _busy, onPressed: _busy ? null : _save),
    ],
  );
}
