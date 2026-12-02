import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import '../creators/creator_profile_screen.dart';
import '../explore/explore_screen.dart';
import '../onboarding/onboarding_kit.dart';
import '../onboarding/waitlist_screen.dart';
import 'account_screen.dart';

/// Edit the signed-in person's profile (traveler or creator).
class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: me.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your profile',
          message: apiErrorMessage(e),
        ),
        data: (person) => person == null
            ? ThEmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Sign in to edit your profile',
                message: 'The saved sign-in expired, so your profile could not be loaded.',
                action: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
                  onPressed: () => context.push(
                    '/login/user?next=${Uri.encodeComponent('/account/edit')}',
                  ),
                  child: const Text('Sign in'),
                ),
              )
            : _EditForm(person: person),
      ),
    );
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({required this.person});

  final Person person;

  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends ConsumerState<_EditForm> {
  late final _name = TextEditingController(text: widget.person.displayName);
  late final _headline = TextEditingController(text: widget.person.headline);
  late final _bio = TextEditingController(text: widget.person.bio);
  late final _link = TextEditingController(
    text: widget.person.socials.isNotEmpty ? widget.person.socials.first.url : '',
  );
  late var _platform =
      widget.person.socials.isNotEmpty ? widget.person.socials.first.platform : 'instagram';
  late var _country = widget.person.country;
  late var _airport = widget.person.homeAirport.toUpperCase();
  late var _hobbies = [...widget.person.hobbies];
  late var _countriesTraveled = [...widget.person.countriesTraveled];
  var _avatar = '';
  var _cover = '';
  var _pending = false;
  var _error = '';

  bool get _creator => widget.person.isCreator;

  @override
  void dispose() {
    for (final c in [_name, _headline, _bio, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Add your name');
      return;
    }
    if (_creator && _bio.text.trim().length < 20) {
      setState(() => _error = 'Write at least a sentence about your trips');
      return;
    }
    if (_link.text.trim().isNotEmpty && webAddress(_link.text).isEmpty) {
      setState(() => _error = 'That link does not look right');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final next = await ref.read(peopleRepositoryProvider).updateMe({
        'displayName': _name.text.trim(),
        'headline': _headline.text.trim(),
        if (_creator || _bio.text.trim().isNotEmpty) 'bio': _bio.text.trim(),
        if (_country.isNotEmpty) 'country': _country,
        if (!_creator) 'homeAirport': _airport,
        'hobbies': _hobbies,
        'countriesTraveled': _countriesTraveled,
        if (_link.text.trim().isNotEmpty)
          'socials': [
            {'platform': _platform, 'url': webAddress(_link.text)},
          ],
        if (_avatar.isNotEmpty) 'avatarDataUrl': _avatar,
        if (_cover.isNotEmpty) 'coverDataUrl': _cover,
      });
      final session = ref.read(sessionProvider).value;
      if (session != null) {
        await ref.read(sessionProvider.notifier).save(
              accessToken: session.token,
              role: session.role,
              username: next.username.isEmpty ? session.username : next.username,
              displayName: next.displayName,
            );
      }
      ref.invalidate(meProvider);
      ref.invalidate(exploreProvider);
      ref.invalidate(profileProvider(widget.person.username));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Profile saved')));
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save your profile'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    return Column(
      children: [
        Expanded(
          child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        FadeSlideIn(
          child: Align(
            alignment: Alignment.centerLeft,
            child: PhotoPickerTile(
              label: 'Profile photo',
              round: true,
              dataUrl: _avatar,
              existingUrl: mediaUrl(widget.person.avatarUrl),
              onChanged: (v) => setState(() => _avatar = v),
            ),
          ),
        ),
        if (_creator) ...[
          const SizedBox(height: 20),
          FadeSlideIn(
            delay: const Duration(milliseconds: 60),
            child: PhotoPickerTile(
              label: 'Cover',
              dataUrl: _cover,
              existingUrl: mediaUrl(widget.person.coverUrl),
              onChanged: (v) => setState(() => _cover = v),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FadeSlideIn(
          delay: const Duration(milliseconds: 100),
          child: StepField(
            controller: _name,
            label: 'Name',
            autofocus: false,
            textCapitalization: TextCapitalization.words,
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 140),
          child: StepField(
            controller: _headline,
            label: 'Headline',
            hint: 'One line under your name',
            autofocus: false,
            maxLength: 80,
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 180),
          child: StepField(
            controller: _bio,
            label: 'About you',
            autofocus: false,
            maxLines: 6,
            minLines: 3,
            maxLength: 600,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        const SizedBox(height: 14),
        FadeSlideIn(
          delay: const Duration(milliseconds: 220),
          child: CountryPickerField(
            countries: countries,
            value: _country,
            label: 'Country',
            onChanged: (v) => setState(() => _country = v),
          ),
        ),
        if (!_creator) ...[
          const SizedBox(height: 24),
          const _SectionLabel('Home airport', hint: 'Flight deals start from here'),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final a in homeAirports)
                ChoiceChip(
                  label: Text('${a.$2} (${a.$1})'),
                  selected: _airport == a.$1,
                  showCheckmark: false,
                  selectedColor: ThColors.primary,
                  labelStyle: TextStyle(
                    color: _airport == a.$1 ? Colors.white : ThColors.foreground,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (on) => setState(() => _airport = on ? a.$1 : ''),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        const _SectionLabel('What you go for'),
        HobbyChips(value: _hobbies, onChanged: (v) => setState(() => _hobbies = v)),
        const SizedBox(height: 24),
        const _SectionLabel('Countries you have been'),
        CountryMultiField(
          countries: countries,
          value: _countriesTraveled,
          onChanged: (v) => setState(() => _countriesTraveled = v),
        ),
        if (_creator) ...[
          const SizedBox(height: 24),
          const _SectionLabel('Your link'),
          SocialLinkField(
            platform: _platform,
            controller: _link,
            onPlatformChanged: (v) => setState(() => _platform = v),
          ),
        ],
      ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedMessage(message: _error),
                PendingButton(
              label: 'Update',
              pendingLabel: 'Updating',
              pending: _pending,
              onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.hint = ''});

  final String text;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (hint.isNotEmpty)
            Text(hint, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
        ],
      ),
    );
  }
}
