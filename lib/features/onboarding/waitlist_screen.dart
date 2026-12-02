import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import 'onboarding_kit.dart';

final allCountriesProvider = FutureProvider<List<CountryItem>>((ref) {
  return ref.watch(peopleRepositoryProvider).loadAllCountries();
});

const _waitlistSteps = 8;

/// Creator waitlist: eight short steps, the last two optional.
class WaitlistScreen extends ConsumerStatefulWidget {
  const WaitlistScreen({super.key});

  @override
  ConsumerState<WaitlistScreen> createState() => _WaitlistScreenState();
}

class _WaitlistScreenState extends ConsumerState<WaitlistScreen> {
  var _step = 0;
  var _pending = false;
  var _error = '';
  var _consent = false;

  final _name = TextEditingController();
  final _link = TextEditingController();
  final _handle = TextEditingController();
  final _bio = TextEditingController();
  var _country = '';
  var _dob = '';
  var _platform = 'instagram';
  var _hobbies = <String>[];
  var _countriesTraveled = <String>[];

  @override
  void dispose() {
    _name.dispose();
    _link.dispose();
    _handle.dispose();
    _bio.dispose();
    super.dispose();
  }

  String _problem() {
    switch (_step) {
      case 0:
        if (_name.text.trim().isEmpty) return 'Add your name';
        if (!_consent) return consentMessage;
      case 1:
        if (_country.isEmpty) return 'Choose your country';
      case 2:
        if (_dob.isEmpty) return 'Add your date of birth';
      case 3:
        if (webAddress(_link.text).isEmpty) {
          return 'Add a link we can open, like instagram.com/you';
        }
      case 4:
        if (!isValidHandle(_handle.text)) return handleHint;
      case 5:
        if (_bio.text.trim().length < 20) return 'Write at least a sentence';
    }
    return '';
  }

  void _back() {
    setState(() => _error = '');
    if (_step == 0) {
      context.go('/login/tcc');
      return;
    }
    setState(() => _step -= 1);
  }

  void _advance() {
    final message = _problem();
    if (message.isNotEmpty) {
      setState(() => _error = message);
      return;
    }
    _next();
  }

  void _next() {
    setState(() => _error = '');
    if (_step >= _waitlistSteps - 1) {
      _submit();
      return;
    }
    setState(() => _step += 1);
  }

  Future<void> _submit() async {
    if (!_consent) {
      setState(() {
        _error = consentMessage;
        _step = 0;
      });
      return;
    }
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await ref.read(peopleRepositoryProvider).submitWaitlist({
        'name': _name.text.trim(),
        'country': _country,
        'dateOfBirth': _dob,
        'socials': [
          {'platform': _platform, 'url': webAddress(_link.text)},
        ],
        'handle': _handle.text.trim(),
        'bio': _bio.text.trim(),
        'hobbies': _hobbies,
        'countriesTraveled': _countriesTraveled,
      });
      if (!mounted) return;
      final first = _name.text.trim().split(RegExp(r'\s+')).first;
      context.go('/join/received?name=${Uri.encodeQueryComponent(first)}');
    } catch (e) {
      if (!mounted) return;
      final message = apiErrorMessage(e, 'Could not send your request');
      setState(() {
        _error = message;
        // Server-side handle clashes belong on the handle step.
        if (RegExp('handle', caseSensitive: false).hasMatch(message)) _step = 4;
      });
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final last = _step == _waitlistSteps - 1;

    final screens = <({String title, String lead, Widget body})>[
      (
        title: 'Your name',
        lead: 'This is the name travelers see on your page.',
        body: Column(
          children: [
            StepField(
              controller: _name,
              label: 'Your name',
              autofillHints: const [AutofillHints.name],
              textCapitalization: TextCapitalization.words,
              onSubmitted: _advance,
            ),
            const SizedBox(height: 14),
            ConsentRow(
              value: _consent,
              onChanged: (v) => setState(() {
                _consent = v;
                if (v && _error == consentMessage) _error = '';
              }),
            ),
          ],
        ),
      ),
      (
        title: 'Where you live',
        lead: 'The country you write from.',
        body: CountryPickerField(
          countries: countries,
          value: _country,
          onChanged: (v) => setState(() {
            _country = v;
            _error = '';
          }),
        ),
      ),
      (
        title: 'When were you born',
        lead: 'Creator accounts are for people 13 and older.',
        body: DateOfBirthField(
          value: _dob,
          onChanged: (v) => setState(() {
            _dob = v;
            _error = '';
          }),
        ),
      ),
      (
        title: 'A link we can check',
        lead: 'One public profile is enough. We use it to confirm you make travel stories.',
        body: SocialLinkField(
          platform: _platform,
          controller: _link,
          onPlatformChanged: (v) => setState(() => _platform = v),
          onSubmitted: _advance,
        ),
      ),
      (
        title: 'Your handle',
        lead: 'This becomes your page, like /u/your-name. Travelers use it to find you.',
        body: StepField(
          controller: _handle,
          label: 'Handle',
          hint: 'your-name',
          prefixText: '@',
          onSubmitted: _advance,
          inputFormatters: [
            _LowerCaseNoSpaces(),
          ],
        ),
      ),
      (
        title: 'A sentence about your trips',
        lead: 'Tell travelers what you write about, in your own words.',
        body: StepField(
          controller: _bio,
          label: 'About you',
          hint: 'I write slow city walks and the meals worth the queue.',
          maxLines: 5,
          minLines: 4,
          maxLength: 600,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          textCapitalization: TextCapitalization.sentences,
        ),
      ),
      (
        title: 'What do you go for',
        lead: 'Pick the kinds of stops you like to write about. You can leave this for later.',
        body: HobbyChips(value: _hobbies, onChanged: (v) => setState(() => _hobbies = v)),
      ),
      (
        title: 'Countries you have been',
        lead: 'Add the places you already know. This can wait.',
        body: CountryMultiField(
          countries: countries,
          value: _countriesTraveled,
          onChanged: (v) => setState(() => _countriesTraveled = v),
        ),
      ),
    ];
    final screen = screens[_step];

    return OnboardingFrame(
      step: _step,
      total: _waitlistSteps,
      title: screen.title,
      lead: screen.lead,
      onBack: _back,
      onContinue: _advance,
      continueLabel: last ? 'Send request' : 'Continue',
      pendingLabel: 'Sending',
      onSkip: _step >= 6 ? _next : null,
      pending: _pending,
      error: _error,
      child: screen.body,
    );
  }
}

class _LowerCaseNoSpaces extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.toLowerCase().replaceAll(RegExp(r'\s'), '');
    return newValue.copyWith(
      text: text,
      selection: TextSelection.collapsed(offset: text.length.clamp(0, text.length)),
    );
  }
}

/// Confirmation after the waitlist request is sent.
class RequestReceivedScreen extends StatelessWidget {
  const RequestReceivedScreen({super.key, this.name = ''});

  final String name;

  @override
  Widget build(BuildContext context) {
    final title = name.isEmpty ? "We've taken your request" : "$name, we've taken your request";
    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              const Align(alignment: Alignment.topCenter, child: ConfettiBurst(height: 320)),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        const SuccessBadge(icon: Icons.send_rounded),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 500),
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const FadeSlideIn(
                          delay: Duration(milliseconds: 650),
                          child: Text(
                            "You're on the list to join as a creator. Our team will follow up with an invite link. Explore whenever you're ready.",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: ThColors.muted, height: 1.55),
                          ),
                        ),
                        const Spacer(flex: 3),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 800),
                          child: Column(
                            children: [
                              FilledButton(
                                onPressed: () => context.go('/'),
                                child: const Text('Explore Travelhues'),
                              ),
                              const SizedBox(height: 4),
                              TextButton(
                                onPressed: () => context.go('/login/tcc'),
                                child: const Text('I already have an invite'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
