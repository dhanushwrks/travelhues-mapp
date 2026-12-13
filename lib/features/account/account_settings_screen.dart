import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../features/auth/auth_repository.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import '../creators/creator_profile_screen.dart';
import '../onboarding/onboarding_kit.dart';
import 'account_screen.dart';

/// Visibility, password, and leaving the account (`/account/settings`).
class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Account settings')),
      body: me.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your account',
          message: apiErrorMessage(e),
          action: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
            onPressed: () => ref.invalidate(meProvider),
            child: const Text('Try again'),
          ),
        ),
        data: (person) => person == null
            ? const ThEmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Sign in to manage your account',
                message: 'The saved sign-in expired.',
              )
            : _Settings(person: person),
      ),
    );
  }
}

class _Settings extends ConsumerStatefulWidget {
  const _Settings({required this.person});

  final Person person;

  @override
  ConsumerState<_Settings> createState() => _SettingsState();
}

enum _AccountAction { disable, delete }

class _SettingsState extends ConsumerState<_Settings> {
  late var _hidden = widget.person.hidden;
  var _savingHidden = false;
  var _hiddenError = '';

  Future<void> _setHidden(bool value) async {
    setState(() {
      _hidden = value;
      _savingHidden = true;
      _hiddenError = '';
    });
    try {
      await ref.read(peopleRepositoryProvider).updateMe({'hidden': value});
      ref.invalidate(meProvider);
      ref.invalidate(profileProvider(widget.person.username));
    } catch (e) {
      if (mounted) {
        setState(() {
          _hidden = !value;
          _hiddenError = apiErrorMessage(e, 'Could not change visibility');
        });
      }
    } finally {
      if (mounted) setState(() => _savingHidden = false);
    }
  }

  Future<void> _leave(_AccountAction action) async {
    final disabling = action == _AccountAction.disable;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _ConfirmLeave(
        title: disabling ? 'Disable account?' : 'Delete account?',
        body: disabling
            ? 'Your profile and the stories, finds, plans, blogs, and hues you published stay hidden until you sign in again.'
            : 'Your account and the content that belongs to it are marked deleted. Sign-in stops working for this account. This cannot be undone from the app.',
        confirmLabel: disabling ? 'Disable account' : 'Delete account',
        pendingLabel: disabling ? 'Disabling' : 'Deleting',
        run: () async {
          final repo = ref.read(peopleRepositoryProvider);
          if (disabling) {
            await repo.disableMe();
          } else {
            await repo.deleteMe();
          }
        },
      ),
    );
    if (ok != true) return;
    await ref.read(authRepositoryProvider).logout();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final creator = widget.person.isCreator;
    var i = 0;
    Widget stagger(Widget child) => FadeSlideIn.index(i++, child: child);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        if (creator) ...[
          stagger(const _Heading('Visibility')),
          stagger(
            _Card(
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _hidden,
                onChanged: _savingHidden ? null : _setHidden,
                title: const Text(
                  'Hide my profile',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _hidden
                      ? 'Hidden. Travelers cannot find your page or stories.'
                      : 'Other people will not see your profile while this is on.',
                  style: const TextStyle(color: ThColors.muted, fontSize: 12),
                ),
              ),
            ),
          ),
          AnimatedMessage(message: _hiddenError),
          const SizedBox(height: 20),
        ],
        stagger(
          _Heading(
            widget.person.hasPassword ? 'Change password' : 'Set a password',
          ),
        ),
        if (!widget.person.hasPassword)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'You sign in with Google. Add a password to also sign in with your email.',
              style: TextStyle(color: ThColors.muted, fontSize: 13),
            ),
          ),
        stagger(_PasswordForm(hasPassword: widget.person.hasPassword)),
        const SizedBox(height: 28),
        stagger(const _Heading('Leave Travelhues')),
        stagger(
          _DangerTile(
            icon: Icons.pause_circle_outline_rounded,
            title: 'Disable account',
            subtitle: 'Hide everything until you sign in again',
            onTap: () => _leave(_AccountAction.disable),
          ),
        ),
        stagger(
          _DangerTile(
            icon: Icons.delete_outline_rounded,
            title: 'Delete account',
            subtitle: 'Your account and content are marked deleted',
            onTap: () => _leave(_AccountAction.delete),
          ),
        ),
      ],
    );
  }
}

class _PasswordForm extends ConsumerStatefulWidget {
  const _PasswordForm({required this.hasPassword});

  final bool hasPassword;

  @override
  ConsumerState<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends ConsumerState<_PasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  var _pending = false;
  var _error = '';

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    String? problem;
    if (widget.hasPassword && _current.text.isEmpty) {
      problem = 'Enter your current password';
    } else if (_next.text.length < 6) {
      problem = 'Use at least 6 characters';
    } else if (_next.text.length > 72) {
      problem = 'That password is too long';
    } else if (_next.text != _confirm.text) {
      problem = 'The two passwords do not match';
    } else if (widget.hasPassword && _next.text == _current.text) {
      problem = 'Choose a password that is different from the current one';
    }
    if (problem != null) {
      setState(() => _error = problem!);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await ref
          .read(peopleRepositoryProvider)
          .changePassword(
            password: _next.text,
            confirmPassword: _confirm.text,
            currentPassword: widget.hasPassword ? _current.text : null,
          );
      for (final c in [_current, _next, _confirm]) {
        c.clear();
      }
      ref.invalidate(meProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.hasPassword ? 'Password changed' : 'Password set',
            ),
          ),
        );
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = apiErrorMessage(e, 'Could not save the password'),
        );
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.hasPassword) ...[
            PasswordField(
              controller: _current,
              label: 'Current password',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
          ],
          PasswordField(
            controller: _next,
            label: widget.hasPassword ? 'New password' : 'Password',
            newPassword: true,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _confirm,
            label: widget.hasPassword
                ? 'Confirm new password'
                : 'Confirm password',
            newPassword: true,
            onSubmitted: _submit,
          ),
          AnimatedMessage(message: _error),
          const SizedBox(height: 8),
          PendingButton(
            label: widget.hasPassword ? 'Change password' : 'Set password',
            pendingLabel: 'Saving',
            pending: _pending,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _ConfirmLeave extends StatefulWidget {
  const _ConfirmLeave({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.pendingLabel,
    required this.run,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final String pendingLabel;
  final Future<void> Function() run;

  @override
  State<_ConfirmLeave> createState() => _ConfirmLeaveState();
}

class _ConfirmLeaveState extends State<_ConfirmLeave> {
  var _pending = false;
  var _error = '';

  Future<void> _confirm() async {
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await widget.run();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _pending = false;
          _error = apiErrorMessage(e, 'Something went wrong. Try again.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.body),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_error, style: const TextStyle(color: ThColors.primary)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _pending ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: _pending ? null : _confirm,
          child: Text(_pending ? widget.pendingLabel : widget.confirmLabel),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    decoration: BoxDecoration(
      color: ThColors.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ThColors.border),
    ),
    child: child,
  );
}

class _DangerTile extends StatelessWidget {
  const _DangerTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: ThColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ThColors.primary.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Icon(icon, color: ThColors.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ThColors.primary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: ThColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
