import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import 'auth_repository.dart';

class LoginChooserScreen extends StatelessWidget {
  const LoginChooserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text(
                'Travelhues',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Choose how you sign in',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: ThColors.muted,
                    ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => context.push('/login/user'),
                child: const Text('Traveler'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => context.push('/login/tcc'),
                child: const Text('Creator'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.push('/login/admin'),
                child: const Text('Admin'),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => context.go('/'),
                child: const Text('Continue as guest'),
              ),
            ],
          ),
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
  });

  final String mode; // login | signup
  final String intent; // traveler | tcc | admin

  @override
  ConsumerState<AuthFormScreen> createState() => _AuthFormScreenState();
}

class _AuthFormScreenState extends ConsumerState<AuthFormScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _displayName = TextEditingController();
  var _pending = false;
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
  bool get _needsConsent => _isSignup || (!_isCreator && !_isSignup);

  Future<void> _submit() async {
    if (_needsConsent && !_consent) {
      setState(() => _error = 'Please accept the terms to continue.');
      return;
    }
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final auth = ref.read(authRepositoryProvider);
      final Session session;
      if (_isSignup) {
        session = await auth.signup(
          email: _email.text.trim(),
          password: _password.text,
          displayName: _displayName.text.trim(),
        );
      } else {
        session = await auth.login(
          email: _email.text.trim(),
          password: _password.text,
          intent: widget.intent == 'admin' ? 'traveler' : widget.intent,
        );
      }
      if (!mounted) return;
      context.go(homeForRole(session.role));
    } catch (e) {
      setState(() => _error = apiErrorMessage(e, 'Could not sign in'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isSignup
        ? 'Create an account'
        : _isCreator
            ? 'Creator sign in'
            : widget.intent == 'admin'
                ? 'Admin sign in'
                : 'Sign in';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
        title: const Text('Travelhues'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            _isCreator
                ? 'Use the email from the invite that opened your creator account.'
                : _isSignup
                    ? 'This account browses stories.'
                    : 'Browse stories from people who have already made the trip.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: ThColors.muted,
                ),
          ),
          const SizedBox(height: 24),
          if (_isSignup) ...[
            TextField(
              controller: _displayName,
              decoration: const InputDecoration(labelText: 'Name'),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            decoration: const InputDecoration(labelText: 'Password'),
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          if (_needsConsent) ...[
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _consent,
              onChanged: (v) => setState(() => _consent = v ?? false),
              title: const Text(
                'I agree to the Terms and Privacy Policy',
                style: TextStyle(fontSize: 14),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_error, style: const TextStyle(color: ThColors.primary)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _pending || (_needsConsent && !_consent) ? null : _submit,
            child: Text(_pending
                ? (_isSignup ? 'Creating account…' : 'Signing in…')
                : (_isSignup ? 'Create account' : 'Sign in')),
          ),
          if (!_isCreator && !_isSignup) ...[
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => context.push('/signup'),
              child: const Text('New to Travelhues? Sign Up'),
            ),
          ],
          if (_isSignup)
            TextButton(
              onPressed: () => context.push('/login/user'),
              child: const Text('Already have an account? Sign in'),
            ),
        ],
      ),
    );
  }
}
