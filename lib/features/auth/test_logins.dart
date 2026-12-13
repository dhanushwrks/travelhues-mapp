import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../intro/intro_store.dart';
import 'auth_repository.dart';

/// One test account that can be signed into with a tap.
class TestAccount {
  const TestAccount({
    required this.label,
    required this.email,
    required this.password,
    required this.intent,
    required this.icon,
  });

  final String label;
  final String email;
  final String password;

  /// `traveler` or `tcc`, as sent to `POST /auth/login`.
  final String intent;
  final IconData icon;
}

/// Test accounts set for this build. Each needs an email and a password.
List<TestAccount> configuredTestAccounts({
  String travelerEmail = AppEnv.testTravelerEmail,
  String travelerPassword = AppEnv.testTravelerPassword,
  String creatorEmail = AppEnv.testCreatorEmail,
  String creatorPassword = AppEnv.testCreatorPassword,
}) {
  bool set(String email, String password) => email.trim().isNotEmpty && password.isNotEmpty;
  return [
    if (set(travelerEmail, travelerPassword))
      TestAccount(
        label: 'Test traveler',
        email: travelerEmail.trim(),
        password: travelerPassword,
        intent: 'traveler',
        icon: Icons.explore_outlined,
      ),
    if (set(creatorEmail, creatorPassword))
      TestAccount(
        label: 'Test creator',
        email: creatorEmail.trim(),
        password: creatorPassword,
        intent: 'tcc',
        icon: Icons.edit_note_rounded,
      ),
  ];
}

/// "Try a test account" buttons. Renders nothing when no test account is set.
class TestLoginButtons extends ConsumerStatefulWidget {
  const TestLoginButtons({super.key, this.next, this.accounts});

  /// Where to go after signing in, if somewhere other than the role's home.
  final String? next;

  /// Overrides the build's accounts (tests).
  final List<TestAccount>? accounts;

  @override
  ConsumerState<TestLoginButtons> createState() => _TestLoginButtonsState();
}

class _TestLoginButtonsState extends ConsumerState<TestLoginButtons> {
  String _pending = '';
  String _error = '';

  Future<void> _signIn(TestAccount account) async {
    setState(() {
      _pending = account.intent;
      _error = '';
    });
    try {
      final session = await ref.read(authRepositoryProvider).login(
            email: account.email,
            password: account.password,
            intent: account.intent,
          );
      if (!mounted) return;
      final destination = safeReturnPath(widget.next) ?? homeForRole(session.role);
      context.go(
        introRouteAfterLogin(
              seen: ref.read(introSeenProvider).asData?.value,
              role: session.role,
              destination: destination,
            ) ??
            destination,
      );
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not sign in to the test account'));
    } finally {
      if (mounted) setState(() => _pending = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts ?? configuredTestAccounts();
    if (accounts.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Test accounts',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          const Text(
            'Sign in with one tap to look around.',
            style: TextStyle(color: ThColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final account in accounts)
                OutlinedButton.icon(
                  onPressed: _pending.isEmpty ? () => _signIn(account) : null,
                  icon: _pending == account.intent
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(account.icon, size: 18),
                  label: Text(account.label),
                ),
            ],
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_error, style: const TextStyle(color: ThColors.primary, fontSize: 13)),
          ],
        ],
      ),
    );
  }
}
