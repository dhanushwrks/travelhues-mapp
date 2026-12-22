import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../intro/intro_store.dart';
import '../onboarding/onboarding_kit.dart';
import 'auth_repository.dart';
import 'test_logins.dart';

class LoginChooserScreen extends StatelessWidget {
  const LoginChooserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(),
                    const FadeSlideIn(child: Center(child: ThLogo(height: 52))),
                    const SizedBox(height: 40),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 120),
                      child: Text(
                        'Come in',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.8,
                            ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const FadeSlideIn(
                      delay: Duration(milliseconds: 200),
                      child: Text(
                        'Choose how you use Travelhues. The two accounts stay separate.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: ThColors.muted, height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 32),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 300),
                      child: _RoleCard(
                        icon: Icons.explore_rounded,
                        title: 'Traveler',
                        body: 'Browse stories and plan trips. Sign in with Google or email.',
                        filled: true,
                        onTap: () => context.push('/login/user'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 400),
                      child: _RoleCard(
                        icon: Icons.edit_note_rounded,
                        title: 'Creator',
                        body: 'Write stories and itineraries. New creators join the waitlist.',
                        onTap: () => context.push('/login/tcc'),
                      ),
                    ),
                    const Spacer(),
                    const FadeSlideIn(
                      delay: Duration(milliseconds: 460),
                      child: TestLoginButtons(),
                    ),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 520),
                      child: Column(
                        children: [
                          TextButton(
                            onPressed: () => context.go('/'),
                            child: const Text('Continue as guest'),
                          ),
                          TextButton(
                            onPressed: () => context.push('/login/admin'),
                            style: TextButton.styleFrom(foregroundColor: ThColors.muted),
                            child: const Text('Admin', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : ThColors.foreground;
    final sub = filled ? Colors.white.withValues(alpha: 0.85) : ThColors.muted;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: filled ? ThColors.primary : ThColors.card,
          borderRadius: BorderRadius.circular(26),
          border: filled ? null : Border.all(color: ThColors.border),
          boxShadow: filled
              ? [
                  BoxShadow(
                    color: ThColors.primary.withValues(alpha: 0.32),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                ]
              : ThShadows.soft,
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: filled ? Colors.white.withValues(alpha: 0.2) : ThColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: filled ? Colors.white : ThColors.primary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: fg)),
                  const SizedBox(height: 3),
                  Text(body, style: TextStyle(color: sub, height: 1.4, fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, color: fg),
          ],
        ),
      ),
    );
  }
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
  var _googlePending = false;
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
  bool get _offersGoogle => !_isCreator && !_isAdmin && AppEnv.supabaseReady;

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
      final back = safeReturnPath(widget.next);
      final destination = back ?? (_isSignup ? '/welcome' : homeForRole(session.role));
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

  Future<void> _google() async {
    if (_needsConsent && !_consent) {
      setState(() => _error = consentMessage);
      return;
    }
    setState(() {
      _googlePending = true;
      _error = '';
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Google sign-in is not available'));
    } finally {
      if (mounted) setState(() => _googlePending = false);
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
            ? 'Save finds, build plans, and unlock flight deals from your city.'
            : _isAdmin
                ? 'Desk access for the Travelhues team.'
                : 'Browse stories from people who have already made the trip.';

    var i = 0;
    Widget stagger(Widget child) => FadeSlideIn(
          delay: Duration(milliseconds: 80 + 60 * i++),
          child: child,
        );

    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => context.canPop() ? context.pop() : context.go('/login'),
                    ),
                  ),
                  stagger(const Center(child: ThLogo(height: 44))),
                  const SizedBox(height: 28),
                  stagger(
                    Text(
                      title,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  stagger(Text(lead, style: const TextStyle(color: ThColors.muted, height: 1.5))),
                  const SizedBox(height: 24),
                  AutofillGroup(
                    child: Column(
                      children: [
                        if (_isSignup) ...[
                          stagger(
                            StepField(
                              controller: _displayName,
                              label: 'Name',
                              autofocus: false,
                              autofillHints: const [AutofillHints.name],
                              textCapitalization: TextCapitalization.words,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        stagger(
                          StepField(
                            controller: _email,
                            label: 'Email',
                            autofocus: false,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                          ),
                        ),
                        const SizedBox(height: 12),
                        stagger(
                          PasswordField(
                            controller: _password,
                            newPassword: _isSignup,
                            onSubmitted: _submit,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_needsConsent) ...[
                    const SizedBox(height: 14),
                    stagger(
                      ConsentRow(
                        value: _consent,
                        onChanged: (v) => setState(() {
                          _consent = v;
                          if (v && _error == consentMessage) _error = '';
                        }),
                      ),
                    ),
                  ],
                  AnimatedMessage(message: _error),
                  const SizedBox(height: 18),
                  stagger(
                    PendingButton(
                      label: _isSignup ? 'Create account' : 'Sign in',
                      pendingLabel: _isSignup ? 'Creating account' : 'Signing in',
                      pending: _pending,
                      onPressed: _googlePending ? null : _submit,
                    ),
                  ),
                  if (_offersGoogle) ...[
                    const SizedBox(height: 16),
                    stagger(
                      const Row(
                        children: [
                          Expanded(child: Divider()),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text('or', style: TextStyle(color: ThColors.muted)),
                          ),
                          Expanded(child: Divider()),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    stagger(
                      PendingButton(
                        outlined: true,
                        icon: Icons.g_mobiledata_rounded,
                        label: 'Continue with Google',
                        pendingLabel: 'Opening Google',
                        pending: _googlePending,
                        onPressed: _pending ? null : _google,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_isCreator) ...[
                    stagger(
                      const Text(
                        'Are you a Travel Creator? Join the waitlist now.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: ThColors.muted, height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 12),
                    stagger(
                      OutlinedButton(
                        onPressed: () => context.push('/join'),
                        child: const Text('Join the waitlist'),
                      ),
                    ),
                    stagger(
                      TextButton(
                        onPressed: _pasteInvite,
                        child: const Text('I have an invite link'),
                      ),
                    ),
                  ] else if (!_isAdmin) ...[
                    stagger(
                      TextButton(
                        onPressed: () {
                          final back = safeReturnPath(widget.next);
                          final target = _isSignup ? '/login/user' : '/signup';
                          context.go(back == null ? target : '$target?next=${Uri.encodeComponent(back)}');
                        },
                        child: Text(
                          _isSignup
                              ? 'Already have an account? Sign in'
                              : 'New to Travelhues? Sign up',
                        ),
                      ),
                    ),
                    if (!_isSignup) ...[
                      const SizedBox(height: 8),
                      stagger(
                        OutlinedButton.icon(
                          onPressed: () => context.push('/login/tcc'),
                          icon: const Icon(Icons.edit_note_rounded),
                          label: const Text('Continue as creator'),
                        ),
                      ),
                      const SizedBox(height: 4),
                      stagger(
                        TextButton(
                          onPressed: () => context.go('/'),
                          child: const Text('Continue as guest'),
                        ),
                      ),
                    ],
                  ],
                  if (!_isSignup && !_isAdmin) ...[
                    const SizedBox(height: 12),
                    stagger(TestLoginButtons(next: widget.next)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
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
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
          onPressed: _open,
          child: const Text('Open'),
        ),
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
