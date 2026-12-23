import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import '../intro/intro_store.dart';
import '../onboarding/onboarding_kit.dart';
import 'auth_repository.dart';
import 'social_sign_in.dart';

class LoginChooserScreen extends StatelessWidget {
  const LoginChooserScreen({super.key});

  @override
  Widget build(BuildContext context) => _CenteredPage(
    title: 'Sign in',
    sub: 'Travellers and creators have separate accounts',
    onBack: () => context.canPop() ? context.pop() : context.go('/'),
    children: [
      _RoleCard(
        icon: Icons.luggage_outlined,
        title: 'I am travelling',
        body: 'Plan trips and keep every booking in one place',
        onTap: () => context.push('/login/user'),
      ),
      _RoleCard(
        icon: Icons.storefront_outlined,
        title: 'I am a creator',
        body: 'Your trips, calls, shop and earnings',
        onTap: () => context.push('/login/tcc'),
      ),
    ],
  );
}

/// The logo, title and what to fill in, in the middle of the screen. Scrolls
/// when there is less room, as with the keyboard open.
class _CenteredPage extends StatelessWidget {
  const _CenteredPage({
    required this.title,
    required this.sub,
    required this.onBack,
    required this.children,
  });

  final String title;
  final String sub;
  final VoidCallback onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Hue.ground,
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: HueRoundButton(
                icon: Icons.arrow_back_ios_new_rounded,
                label: 'Back',
                onTap: onBack,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                // The space under it makes up for the bar above.
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (box.maxHeight - 56).clamp(0, double.infinity),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: HueLogo(size: 52)),
                      const SizedBox(height: 14),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Hue.display(27),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        textAlign: TextAlign.center,
                        style: Hue.body(14, color: Hue.muted, height: 1.4),
                      ),
                      const SizedBox(height: 24),
                      for (final (i, child) in children.indexed) ...[
                        if (i > 0) const SizedBox(height: 18),
                        child,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    onTap: onTap,
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Hue.brandSoft,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: Hue.link),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(16, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                body,
                style: Hue.body(13, color: Hue.muted, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

class AuthFormScreen extends ConsumerStatefulWidget {
  const AuthFormScreen({
    super.key,
    required this.mode,
    required this.intent,
    this.next,
  });

  final String mode; // login | signup
  final String intent; // traveler | tcc | admin
  final String? next;

  @override
  ConsumerState<AuthFormScreen> createState() => _AuthFormScreenState();
}

class _AuthFormScreenState extends ConsumerState<AuthFormScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _displayName = TextEditingController();
  var _pending = false;
  SocialAccount? _opening;
  var _error = '';
  var _consent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  bool get _isSignup => widget.mode == 'signup';
  bool get _isCreator => widget.intent == 'tcc';
  bool get _isAdmin => widget.intent == 'admin';
  bool get _needsConsent => _isSignup || (!_isCreator && !_isAdmin);
  bool get _offersSocial => !_isCreator && !_isAdmin && AppEnv.supabaseReady;

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (_isSignup && _displayName.text.trim().isEmpty) {
      setState(() => _error = 'Add your name');
      return;
    }
    if (!email.contains('@')) {
      setState(() => _error = 'Enter a valid email address');
      return;
    }
    if (_password.text.length < (_isSignup ? 6 : 1)) {
      setState(() => _error = _isSignup ? 'Use a password of at least 6 characters' : 'Enter your password');
      return;
    }
    if (_needsConsent && !_consent) {
      setState(() => _error = consentMessage);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final auth = ref.read(authRepositoryProvider);
      final Session session;
      if (_isSignup) {
        session = await auth.signup(
          email: email,
          password: _password.text,
          displayName: _displayName.text.trim(),
        );
      } else {
        session = await auth.login(
          email: email,
          password: _password.text,
          intent: _isAdmin ? 'traveler' : widget.intent,
        );
      }
      if (!mounted) return;
      final destination = landingAfterLogin(session.role, safeReturnPath(widget.next));
      // The walkthrough comes first, then on to where they were going.
      context.go(
        introRouteAfterLogin(
              seen: ref.read(introSeenProvider).asData?.value,
              role: session.role,
              destination: destination,
            ) ??
            destination,
      );
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not sign in'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _social(SocialAccount account) async {
    FocusScope.of(context).unfocus();
    if (_needsConsent && !_consent) {
      if (!await askConsent(context) || !mounted) return;
      _consent = true;
    }
    setState(() {
      _opening = account;
      _error = '';
    });
    try {
      await ref.read(authRepositoryProvider).signInWith(account);
    } catch (e) {
      final name = account == SocialAccount.google ? 'Google' : 'Facebook';
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not open $name. Try again, or use your email.'));
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _pasteInvite() async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => const _InviteLinkDialog(),
    );
    final token = _inviteToken(value ?? '');
    if (token.isNotEmpty && mounted) context.push('/join/$token');
  }

  @override
  Widget build(BuildContext context) {
    final title = _isSignup
        ? 'Create an account'
        : _isCreator
            ? 'Creator sign in'
            : _isAdmin
                ? 'Admin sign in'
                : 'Sign in';
    final lead = _isCreator
        ? 'Use the email from the invite that opened your creator account.'
        : _isSignup
            ? 'Plan trips, keep every booking together, and share them.'
            : _isAdmin
                ? 'Desk access for the Travelhues team.'
                : 'Your trips and bookings are waiting.';

    return _CenteredPage(
      onBack: () => context.canPop() ? context.pop() : context.go('/login'),
      title: title,
      sub: lead,
      children: [
        HueFormTheme(
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_offersSocial)
                  SocialButtons(
                    busy: _opening,
                    enabled: !_pending && _opening == null,
                    onPick: _social,
                  ),
                if (_isSignup) ...[
                  StepField(
                    controller: _displayName,
                    label: 'Name',
                    autofocus: false,
                    autofillHints: const [AutofillHints.name],
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: 12),
                ],
                StepField(
                  controller: _email,
                  label: 'Email',
                  autofocus: false,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                ),
                const SizedBox(height: 12),
                PasswordField(
                  controller: _password,
                  newPassword: _isSignup,
                  onSubmitted: _submit,
                ),
                if (_needsConsent) ...[
                  const SizedBox(height: 12),
                  ConsentRow(
                    value: _consent,
                    onChanged: (v) => setState(() {
                      _consent = v;
                      if (v && _error == consentMessage) _error = '';
                    }),
                  ),
                ],
                const SizedBox(height: 16),
                HueProblem(_error),
                HueButton(
                  _isSignup ? 'Create account' : 'Sign in',
                  busy: _pending,
                  onPressed: _opening != null ? null : _submit,
                ),
              ],
            ),
          ),
        ),
        if (_isCreator)
          HueGroup(
            title: 'Not a creator yet?',
            children: [
              HueRow(
                icon: Icons.person_add_alt_outlined,
                title: 'Ask to join',
                sub: 'We read every request',
                onTap: () => context.push('/join'),
              ),
              HueRow(
                icon: Icons.link_rounded,
                title: 'I have an invite link',
                onTap: _pasteInvite,
              ),
            ],
          )
        else if (!_isAdmin)
          Center(
            child: TextButton(
              onPressed: () {
                final back = safeReturnPath(widget.next);
                final target = _isSignup ? '/login/user' : '/signup';
                context.pushReplacement(
                  back == null
                      ? target
                      : '$target?next=${Uri.encodeComponent(back)}',
                );
              },
              child: Text(
                _isSignup
                    ? 'Already have an account? Sign in'
                    : 'New here? Create an account',
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
          ),
      ],
    );
  }
}

/// Asks for an invite link. The dialog owns its controller so the field is
/// never left holding a disposed controller while the dialog animates out.
class _InviteLinkDialog extends StatefulWidget {
  const _InviteLinkDialog();

  @override
  State<_InviteLinkDialog> createState() => _InviteLinkDialogState();
}

class _InviteLinkDialogState extends State<_InviteLinkDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() => Navigator.pop(context, _controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Open your invite'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _open(),
        decoration: const InputDecoration(
          labelText: 'Invite link',
          hintText: 'Paste the link you were sent',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _open, child: const Text('Open')),
      ],
    );
  }
}

/// Accepts a full invite link (`…/join/<token>`) or a bare token.
String _inviteToken(String input) {
  final text = input.trim();
  if (text.isEmpty) return '';
  final uri = Uri.tryParse(text);
  if (uri != null && uri.pathSegments.isNotEmpty) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final join = segments.indexOf('join');
    if (join >= 0 && join + 1 < segments.length) return segments[join + 1];
    return segments.last;
  }
  return text;
}
