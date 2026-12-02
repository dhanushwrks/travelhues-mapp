import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../shared/models/people.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import 'onboarding_kit.dart';
import 'waitlist_screen.dart';

final inviteProvider =
    FutureProvider.autoDispose.family<InviteLookup, String>((ref, token) {
  return ref.watch(peopleRepositoryProvider).lookupInvite(token);
});

/// Entry point for `/join/:token` — checks the link, then runs the stepper.
class InviteScreen extends ConsumerWidget {
  const InviteScreen({super.key, required this.token});

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lookup = ref.watch(inviteProvider(token));
    return lookup.when(
      loading: () => const Scaffold(body: SafeArea(child: ThLoading(rows: 2))),
      error: (e, _) => _ClosedInvite(message: apiErrorMessage(e)),
      data: (result) => result.isOpen
          ? _InviteStepper(token: token, prefill: result.prefill)
          : _ClosedInvite(message: result.closedReason ?? ''),
    );
  }
}

class _ClosedInvite extends StatelessWidget {
  const _ClosedInvite({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ThEmptyState(
          icon: Icons.link_off_rounded,
          title: 'This link is closed',
          message: message.isEmpty ? 'Ask the desk for a new invite.' : message,
          action: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(
                onPressed: () => context.go('/join'),
                child: const Text('Join the waitlist'),
              ),
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('Back to sign in'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _inviteSteps = 11;

class _InviteStepper extends ConsumerStatefulWidget {
  const _InviteStepper({required this.token, required this.prefill});

  final String token;
  final InvitePrefill? prefill;

  @override
  ConsumerState<_InviteStepper> createState() => _InviteStepperState();
}

class _InviteStepperState extends ConsumerState<_InviteStepper> {
  var _step = 0;
  var _pending = false;
  var _error = '';
  var _consent = false;
  Session? _created;

  final _email = TextEditingController();
  final _password = TextEditingController();
  late final _name = TextEditingController(text: widget.prefill?.name ?? '');
  late final _handle = TextEditingController(text: widget.prefill?.handle ?? '');
  final _headline = TextEditingController();
  late final _bio = TextEditingController(text: widget.prefill?.bio ?? '');
  late final _link = TextEditingController(
    text: (widget.prefill?.socials.isNotEmpty ?? false) ? widget.prefill!.socials.first.url : '',
  );
  late var _platform = (widget.prefill?.socials.isNotEmpty ?? false)
      ? widget.prefill!.socials.first.platform
      : 'instagram';
  late var _country = widget.prefill?.country ?? '';
  late var _dob = widget.prefill?.dateOfBirth ?? '';
  late var _hobbies = [...?widget.prefill?.hobbies];
  late var _countriesTraveled = [...?widget.prefill?.countriesTraveled];
  var _avatar = '';
  var _cover = '';

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _handle, _headline, _bio, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  String _problem() {
    switch (_step) {
      case 0:
        if (!_email.text.contains('@') || _password.text.length < 6) {
          return 'Add an email and a password of at least 6 characters';
        }
        if (!_consent) return consentMessage;
      case 1:
        if (!isValidHandle(_handle.text)) return handleHint;
      case 2:
        if (_name.text.trim().isEmpty) return 'Add your name';
      case 3:
        if (_bio.text.trim().length < 20) return 'Write at least a sentence';
      case 4:
        if (_country.isEmpty) return 'Choose your country';
      case 5:
        if (_dob.isEmpty) return 'Add your date of birth';
      case 6:
        if (webAddress(_link.text).isEmpty) return 'Add a link we can open';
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
    if (_step >= _inviteSteps - 1) {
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
      final session = await ref.read(peopleRepositoryProvider).redeemInvite(widget.token, {
        'email': _email.text.trim(),
        'password': _password.text,
        'name': _name.text.trim(),
        'country': _country,
        'dateOfBirth': _dob,
        'handle': _handle.text.trim(),
        'headline': _headline.text.trim(),
        'bio': _bio.text.trim(),
        'hobbies': _hobbies,
        'countriesTraveled': _countriesTraveled,
        'socials': [
          {'platform': _platform, 'url': webAddress(_link.text)},
        ],
        if (_avatar.isNotEmpty) 'avatarDataUrl': _avatar,
        if (_cover.isNotEmpty) 'coverDataUrl': _cover,
      });
      if (!mounted) return;
      setState(() => _created = session);
    } catch (e) {
      if (!mounted) return;
      final message = apiErrorMessage(e, 'Could not create the account');
      setState(() {
        _error = message;
        if (RegExp('handle', caseSensitive: false).hasMatch(message)) {
          _step = 1;
        } else if (RegExp('email', caseSensitive: false).hasMatch(message)) {
          _step = 0;
        }
      });
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    if (created != null) return CreatorWelcome(session: created);

    final countries = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final last = _step == _inviteSteps - 1;

    final screens = <({String title, String lead, Widget body})>[
      (
        title: 'Your sign in',
        lead: 'This email and password open the creator account. The invite works once.',
        body: Column(
          children: [
            StepField(
              controller: _email,
              label: 'Email',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _password,
              newPassword: true,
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
        title: 'Your handle',
        lead: 'This is the address of your page. Travelers find you here.',
        body: StepField(
          controller: _handle,
          label: 'Handle',
          hint: 'your-name',
          prefixText: '@',
          onSubmitted: _advance,
          inputFormatters: [_LowerNoSpaces()],
        ),
      ),
      (
        title: 'Your name',
        lead: 'This is the name on your page.',
        body: StepField(
          controller: _name,
          label: 'Your name',
          autofillHints: const [AutofillHints.name],
          textCapitalization: TextCapitalization.words,
          onSubmitted: _advance,
        ),
      ),
      (
        title: 'A sentence about your trips',
        lead: 'Tell travelers what you write about.',
        body: StepField(
          controller: _bio,
          label: 'About you',
          maxLines: 5,
          minLines: 4,
          maxLength: 600,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          textCapitalization: TextCapitalization.sentences,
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
        lead: 'The public profile the desk already looked at. You can correct it.',
        body: SocialLinkField(
          platform: _platform,
          controller: _link,
          onPlatformChanged: (v) => setState(() => _platform = v),
          onSubmitted: _advance,
        ),
      ),
      (
        title: 'A short headline',
        lead: 'One line under your name. You can add it later.',
        body: StepField(
          controller: _headline,
          label: 'Headline',
          hint: 'Slow routes through cities',
          maxLength: 80,
          textInputAction: TextInputAction.done,
          onSubmitted: _next,
        ),
      ),
      (
        title: 'What do you go for',
        lead: 'The kinds of stops you like to write about.',
        body: HobbyChips(value: _hobbies, onChanged: (v) => setState(() => _hobbies = v)),
      ),
      (
        title: 'Countries you have been',
        lead: 'Add the places you already know.',
        body: CountryMultiField(
          countries: countries,
          value: _countriesTraveled,
          onChanged: (v) => setState(() => _countriesTraveled = v),
        ),
      ),
      (
        title: 'How you appear',
        lead: 'A profile photo and a cover. Both can wait.',
        body: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: PhotoPickerTile(
                label: 'Profile photo',
                round: true,
                dataUrl: _avatar,
                onChanged: (v) => setState(() => _avatar = v),
              ),
            ),
            const SizedBox(height: 20),
            PhotoPickerTile(
              label: 'Cover',
              dataUrl: _cover,
              onChanged: (v) => setState(() => _cover = v),
            ),
          ],
        ),
      ),
    ];
    final screen = screens[_step];

    return OnboardingFrame(
      step: _step,
      total: _inviteSteps,
      title: screen.title,
      lead: screen.lead,
      onBack: _back,
      onContinue: _advance,
      continueLabel: last ? 'Create account' : 'Continue',
      pendingLabel: 'Creating account',
      onSkip: _step >= 7 ? _next : null,
      pending: _pending,
      error: _error,
      child: screen.body,
    );
  }
}

class _LowerNoSpaces extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.toLowerCase().replaceAll(RegExp(r'\s'), '');
    return newValue.copyWith(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Celebration after a creator account is created.
class CreatorWelcome extends StatelessWidget {
  const CreatorWelcome({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              const Align(alignment: Alignment.topCenter, child: ConfettiBurst(height: 340)),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        const SuccessBadge(),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 500),
                          child: Text(
                            'Welcome, ${session.firstName}',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 650),
                          child: Text(
                            'Your creator page is live at @${session.username}. Start with a story: pin your finds, then build the day-by-day plan.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: ThColors.muted, height: 1.55),
                          ),
                        ),
                        const Spacer(flex: 3),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 800),
                          child: Column(
                            children: [
                              FilledButton(
                                onPressed: () => context.go('/studio/new'),
                                child: const Text('Write your first story'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () => context.go('/storefront'),
                                child: const Text('Go to my home'),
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
