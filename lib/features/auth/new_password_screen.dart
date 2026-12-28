import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import '../intro/intro_store.dart';
import '../onboarding/onboarding_kit.dart';
import 'auth_repository.dart';
import 'login_screens.dart' show CenteredPage;

/// A new password for a forgotten one, for travellers and creators: a code by
/// email, then the code with the new password. It signs them in too.
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({
    super.key,
    this.creator = false,
    this.email = '',
    this.next,
  });

  /// They came from the creator sign-in. Only for the way back.
  final bool creator;

  /// What they typed there.
  final String email;

  /// The page they were on their way to.
  final String? next;

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordState();
}

class _NewPasswordState extends ConsumerState<NewPasswordScreen> {
  static const _pause = 60;

  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();

  /// Where the code went. Empty: not asked for yet.
  String _sentTo = '';
  bool _busy = false;
  String _error = '';

  /// Seconds until another code can be asked for.
  int _wait = 0;
  Timer? _clock;

  @override
  void dispose() {
    _clock?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _startClock() {
    _clock?.cancel();
    _wait = _pause;
    _clock = Timer.periodic(const Duration(seconds: 1), (clock) {
      if (!mounted) return clock.cancel();
      setState(() => _wait -= 1);
      if (_wait <= 0) clock.cancel();
    });
  }

  Future<void> _run(Future<void> Function() call, String failed) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await call();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, failed));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Enter a valid email address');
      return;
    }
    await _run(() async {
      await ref.read(authRepositoryProvider).forgotPassword(email);
      if (!mounted) return;
      setState(() {
        _sentTo = email;
        _code.clear();
        _startClock();
      });
    }, 'Could not send the code. Try again.');
  }

  Future<void> _save() async {
    if (_code.text.length < 6) {
      setState(() => _error = 'Type the 6 digits from the email');
      return;
    }
    if (_password.text.length < 6) {
      setState(() => _error = 'Use a password of at least 6 characters');
      return;
    }
    await _run(() async {
      final session = await ref
          .read(authRepositoryProvider)
          .newPassword(
            email: _sentTo,
            code: _code.text,
            password: _password.text,
          );
      TextInput.finishAutofillContext();
      if (!mounted) return;
      hueToast(context, 'Password changed. You are signed in.');
      final destination = landingAfterLogin(
        session.role,
        safeReturnPath(widget.next),
      );
      context.go(
        introRouteAfterLogin(
              seen: ref.read(introSeenProvider).asData?.value,
              role: session.role,
              destination: destination,
            ) ??
            destination,
      );
    }, 'Could not change the password. Try again.');
  }

  void _back() {
    if (_sentTo.isNotEmpty) {
      setState(() {
        _sentTo = '';
        _error = '';
      });
    } else if (context.canPop()) {
      context.pop();
    } else if (ref.read(sessionProvider).value != null) {
      context.go('/account/settings');
    } else {
      context.go(widget.creator ? '/login/tcc' : '/login/user');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo.isNotEmpty;
    return PopScope(
      // The phone's Back goes from the code to the email first, as the arrow.
      canPop: !sent,
      onPopInvokedWithResult: (left, _) {
        if (!left) _back();
      },
      child: CenteredPage(
        onBack: _back,
        title: sent ? 'Check your email' : 'Forgot your password?',
        sub: sent
            ? 'If $_sentTo has an account, a 6-digit code is on its way. It works for 15 minutes.'
            : 'Type the email of your account. We send a code to choose a new one.',
        children: [
          HueFormTheme(
            child: AutofillGroup(
              child: HueSwap(
                id: sent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!sent)
                      StepField(
                        controller: _email,
                        label: 'Email',
                        autofocus: widget.email.isEmpty,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.done,
                        onSubmitted: _send,
                      )
                    else ...[
                      StepField(
                        controller: _code,
                        label: 'Code from the email',
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                      ),
                      const SizedBox(height: 12),
                      PasswordField(
                        controller: _password,
                        label: 'New password',
                        newPassword: true,
                        onSubmitted: _save,
                      ),
                    ],
                    const SizedBox(height: 16),
                    HueProblem(_error),
                    HueButton(
                      sent ? 'Save and sign in' : 'Send me a code',
                      busy: _busy,
                      onPressed: sent ? _save : _send,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (sent)
            Center(
              child: TextButton(
                onPressed: _wait > 0 || _busy ? null : _send,
                child: Text(
                  _wait > 0
                      ? 'No email? Look in spam, or ask again in $_wait s'
                      : 'Send a new code',
                  textAlign: TextAlign.center,
                  style: Hue.body(
                    14,
                    weight: FontWeight.w700,
                    color: _wait > 0 ? Hue.muted : Hue.link,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
