import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../features/auth/auth_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/where.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../creators/creator_profile_screen.dart';
import '../onboarding/onboarding_kit.dart';
import 'account_kit.dart';
import 'account_screen.dart';

/// Visibility, password, and leaving the account (`/account/settings`).
class AccountSettingsScreen extends ConsumerWidget {
  const AccountSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    return HuePage(
      back: true,
      onBack: () => context.canPop() ? context.pop() : context.go('/account'),
      title: 'Password and account',
      children: me.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 220)],
        error: (e, _) => [
          HueError(error: e, onRetry: () => ref.invalidate(meProvider)),
        ],
        data: (person) => [
          if (person == null) ...[
            Text(
              'Your sign-in ran out. Sign in again to manage your account.',
              style: Hue.body(15, color: Hue.ink2, height: 1.45),
            ),
            HueButton(
              'Sign in',
              onPressed: () => context.push(
                '/login/user?next=${Uri.encodeComponent('/account/settings')}',
              ),
            ),
          ] else
            HueFormTheme(child: _Settings(person: person)),
        ],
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
        title: disabling ? 'Pause account?' : 'Delete account?',
        body: disabling
            ? widget.person.isCreator
                  ? 'Your profile and the stories, finds, plans, blogs, and hues you published stay hidden until you sign in again.'
                  : 'You are signed out. Your trips and bookings are kept, and come back when you sign in again.'
            : 'This cannot be undone. We delete your profile, trips, bookings, tickets and saved places${widget.person.isCreator ? ', and your page with everything on it' : ''}.\n\nTrips you own also disappear for people you shared them with. Bookings made with other companies are not cancelled. Finished orders stay as payment records, without your name.',
        typeToConfirm: disabling ? '' : 'DELETE',
        confirmLabel: disabling ? 'Pause account' : 'Delete account',
        pendingLabel: disabling ? 'Pausing' : 'Deleting',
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
    if (!mounted) return;
    if (!disabling) hueToast(context, 'Your account is deleted');
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final hasPassword = widget.person.hasPassword;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.person.isCreator) ...[
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: HueSwitchRow(
              title: 'Hide my profile',
              sub: _hidden
                  ? 'Hidden. Travelers cannot find your page or stories.'
                  : 'Other people will not see your profile while this is on.',
              value: _hidden,
              onChanged: (v) {
                if (!_savingHidden) _setHidden(v);
              },
            ),
          ),
          if (_hiddenError.isNotEmpty) ...[
            const SizedBox(height: 10),
            HueProblem(_hiddenError),
          ],
          const SizedBox(height: 22),
        ],
        Text(
          hasPassword ? 'Change password' : 'Set a password',
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (!hasPassword) ...[
          Text(
            'You sign in with Google. Add a password to also sign in with your email.',
            style: Hue.body(14, color: Hue.muted, height: 1.4),
          ),
          const SizedBox(height: 10),
        ],
        _PasswordForm(hasPassword: hasPassword),
        const SizedBox(height: 28),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: HueSwitchRow(
            title: 'Use my location',
            sub:
                'For places near you and where your trips start. It stays on this phone.',
            value: ref.watch(whereProvider) != null,
            onChanged: (on) => on
                ? askWhere(context, ref)
                : ref.read(whereProvider.notifier).turnOff(),
          ),
        ),
        const SizedBox(height: 22),
        HueGroup(
          title: 'Leave Travelhues',
          children: [
            HueRow(
              icon: Icons.pause_circle_outline_rounded,
              title: 'Pause account',
              sub: 'Everything is kept until you sign in again',
              warn: true,
              onTap: () => _leave(_AccountAction.disable),
            ),
            HueRow(
              icon: Icons.delete_outline_rounded,
              title: 'Delete account',
              sub: 'Remove your account, trips and bookings for good',
              warn: true,
              onTap: () => _leave(_AccountAction.delete),
            ),
          ],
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
      hueToast(
        context,
        widget.hasPassword ? 'Password changed' : 'Password set',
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
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => context.push('/new-password?next=/account/settings'),
                child: Text(
                  'Forgot password?',
                  style: Hue.body(
                    14,
                    weight: FontWeight.w700,
                    color: Hue.link,
                  ),
                ),
              ),
            ),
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
          const SizedBox(height: 14),
          HueProblem(_error),
          HueButton(
            _pending
                ? 'Saving'
                : widget.hasPassword
                ? 'Change password'
                : 'Set password',
            busy: _pending,
            onPressed: _pending ? null : _submit,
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
    this.typeToConfirm = '',
  });

  final String title;
  final String body;
  final String confirmLabel;
  final String pendingLabel;
  final Future<void> Function() run;

  /// When set, the button stays off until this word is typed.
  final String typeToConfirm;

  @override
  State<_ConfirmLeave> createState() => _ConfirmLeaveState();
}

class _ConfirmLeaveState extends State<_ConfirmLeave> {
  final _typed = TextEditingController();
  var _pending = false;
  var _error = '';

  bool get _ready =>
      _typed.text.trim().toUpperCase() == widget.typeToConfirm.toUpperCase();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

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
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.body),
          if (widget.typeToConfirm.isNotEmpty) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _typed,
              enabled: !_pending,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Type ${widget.typeToConfirm} to confirm',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_error, style: Hue.body(14, color: Hue.warn)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _pending ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(110, 44),
            backgroundColor: Hue.earth,
          ),
          onPressed: _pending || !_ready ? null : _confirm,
          child: Text(_pending ? widget.pendingLabel : widget.confirmLabel),
        ),
      ],
    );
  }
}
