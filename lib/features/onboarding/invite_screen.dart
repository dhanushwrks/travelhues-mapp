import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/models/people.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/widgets/motion.dart';
import '../account/account_kit.dart';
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

/// Only what an account needs. Bio, photo and the rest are in the guided
/// setup that follows (`/creator/setup`), where they can be skipped.
const _inviteSteps = 4;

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
  late final _link = TextEditingController(
    text: (widget.prefill?.socials.isNotEmpty ?? false) ? widget.prefill!.socials.first.url : '',
  );
  late var _platform = (widget.prefill?.socials.isNotEmpty ?? false)
      ? widget.prefill!.socials.first.platform
      : 'instagram';
  late var _country = widget.prefill?.country ?? '';
  late var _dob = widget.prefill?.dateOfBirth ?? '';

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _handle, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  /// They travel with us already: the creator side opens on that account.
  bool get _joined => ref.read(sessionProvider).value != null;

  String _problem() {
    switch (_step) {
      case 0:
        if (!_joined && (!_email.text.contains('@') || _password.text.length < 6)) {
          return 'Add an email and a password of at least 6 characters';
        }
        if (!_consent) return consentMessage;
      case 1:
        if (_name.text.trim().isEmpty) return 'Add your name';
        if (!isValidHandle(_handle.text)) return handleHint;
      case 2:
        if (_country.isEmpty) return 'Choose your country';
        if (_dob.isEmpty) return 'Add your date of birth';
      case 3:
        if (webAddress(_link.text).isEmpty) return 'Add a link we can open';
    }
    return '';
  }

  void _back() {
    setState(() => _error = '');
    if (_step == 0) {
      context.canPop() ? context.pop() : context.go(_joined ? '/' : '/login');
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
    final bio = widget.prefill?.bio.trim() ?? '';
    try {
      final session = await ref.read(peopleRepositoryProvider).redeemInvite(widget.token, {
        if (!_joined) ...{
          'email': _email.text.trim(),
          'password': _password.text,
        },
        'name': _name.text.trim(),
        'country': _country,
        'dateOfBirth': _dob,
        'handle': _handle.text.trim(),
        // Answers from the waitlist form come along; new creators add these later.
        'bio': bio.length < 20 ? '' : bio,
        'hobbies': widget.prefill?.hobbies ?? const <String>[],
        'countriesTraveled': widget.prefill?.countriesTraveled ?? const <String>[],
        'socials': [
          {'platform': _platform, 'url': webAddress(_link.text)},
        ],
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

    final mine = ref.watch(sessionProvider).value;
    final countries = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final last = _step == _inviteSteps - 1;

    final screens = <({String title, String lead, Widget body})>[
      (
        title: mine == null ? 'Your sign in' : 'Use the account you have',
        lead: mine == null
            ? 'Have a Travelhues account? Use the same email and password, and it becomes your creator account too.'
            : 'You are signed in as ${mine.displayName}. Your trips and bookings stay as they are, and you can switch between travelling and creating.',
        body: Column(
          children: [
            if (mine == null) ...[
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
            ] else
              Text(
                'Your country, what you go for and the countries you visited will show on your creator page.',
                style: Hue.body(14, color: Hue.muted, height: 1.45),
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
        title: 'Your name and handle',
        lead: 'Your handle is the address of your page. Travelers find you there.',
        body: Column(
          children: [
            StepField(
              controller: _name,
              label: 'Your name',
              autofillHints: const [AutofillHints.name],
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            StepField(
              controller: _handle,
              label: 'Handle',
              hint: 'your-name',
              prefixText: '@',
              onSubmitted: _advance,
              inputFormatters: [_LowerNoSpaces()],
            ),
          ],
        ),
      ),
      (
        title: 'Where you live, and your birthday',
        lead: 'Creators need to be 13 or older. Only your country shows on your page.',
        body: Column(
          children: [
            CountryPickerField(
              countries: countries,
              value: _country,
              onChanged: (v) => setState(() {
                _country = v;
                _error = '';
              }),
            ),
            const SizedBox(height: 12),
            DateOfBirthField(
              value: _dob,
              onChanged: (v) => setState(() {
                _dob = v;
                _error = '';
              }),
            ),
          ],
        ),
      ),
      (
        title: 'Your main channel',
        lead: 'The profile where people follow you. You can add more later.',
        body: SocialLinkField(
          platform: _platform,
          controller: _link,
          onPlatformChanged: (v) => setState(() => _platform = v),
          onSubmitted: _advance,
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
      continueLabel: last
          ? mine == null
                ? 'Create account'
                : 'Open my creator side' : 'Continue',
      pendingLabel: 'Creating account',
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
      body: HueStage(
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
                            '@${session.username} is yours. Next, set up what travellers can book and see. It takes about five minutes, and you can skip any part.',
                            textAlign: TextAlign.center,
                            style: Hue.body(14, color: Hue.muted, height: 1.5),
                          ),
                        ),
                        const Spacer(flex: 3),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 800),
                          child: Column(
                            children: [
                              FilledButton(
                                onPressed: () => context.go('/creator/setup'),
                                child: const Text('Set up my page'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () => context.go('/storefront'),
                                child: const Text('Later'),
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
