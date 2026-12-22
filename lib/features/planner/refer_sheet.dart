import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_repository.dart';
import 'travel_booking.dart' show tripInput;

/// Tell us about a travel creator who should be here, then follow what happened.
Future<void> showReferSheet(BuildContext context) => showHueSheet<void>(
  context,
  title: 'Refer a travel creator',
  sub: 'Whose trips would you want to follow? Tell us and we will invite them.',
  builder: (_, _) => const _Refer(),
);

const _platforms = [
  (id: 'instagram', name: 'Instagram'),
  (id: 'youtube', name: 'YouTube'),
  (id: 'tiktok', name: 'TikTok'),
  (id: 'facebook', name: 'Facebook'),
  (id: 'x', name: 'X'),
  (id: 'website', name: 'Website'),
];

class _Refer extends ConsumerStatefulWidget {
  const _Refer();

  @override
  ConsumerState<_Refer> createState() => _ReferState();
}

class _ReferState extends ConsumerState<_Refer> {
  final _name = TextEditingController();
  final _link = TextEditingController();
  final _note = TextEditingController();
  String _platform = 'instagram';
  bool _busy = false;
  String _error = '';

  /// Just referred: shown with a way to tell them.
  String _done = '';

  @override
  void dispose() {
    _name.dispose();
    _link.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final name = _name.text.trim();
      await ref.read(plannerRepositoryProvider).refer({
        'name': name,
        'platform': _platform,
        'link': _link.text.trim(),
        'note': _note.text.trim(),
      });
      ref.invalidate(referralsProvider);
      if (!mounted) return;
      _name.clear();
      _link.clear();
      _note.clear();
      setState(() => _done = name);
    } catch (e) {
      if (mounted) setState(() => _error = hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(String name, String url) => Share.share(
    'Hi $name, I think your trips belong on Travelhues. Creators share their itineraries there and earn from them. You can apply here: $url',
  );

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(referralsProvider).asData?.value;
    final ready = _name.text.trim().isNotEmpty && _link.text.trim().length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_done.isNotEmpty) ...[
          HueCard(
            color: Hue.mint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Thank you. We have $_done on our list.',
                  style: Hue.body(
                    15,
                    weight: FontWeight.w700,
                    color: Hue.green,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'If you know them, send the link yourself. A friend works better than a stranger.',
                  style: Hue.body(13, color: Hue.green, height: 1.4),
                ),
                const SizedBox(height: 12),
                HueButton(
                  'Send them the link',
                  icon: Icons.ios_share_rounded,
                  onPressed: mine == null || mine.shareUrl.isEmpty
                      ? null
                      : () => _share(_done, mine.shareUrl),
                ),
                TextButton(
                  onPressed: () => setState(() => _done = ''),
                  child: Text(
                    'Refer someone else',
                    style: Hue.body(
                      14,
                      weight: FontWeight.w600,
                      color: Hue.green,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            style: Hue.body(14),
            decoration: tripInput('', label: 'Their name'),
          ),
          const SizedBox(height: 14),
          Text(
            'Where do they post?',
            style: Hue.body(14, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          HueChipWrap(
            options: [for (final p in _platforms) p.name],
            isSelected: (v) =>
                _platforms.firstWhere((p) => p.name == v).id == _platform,
            onTap: (v) => setState(
              () => _platform = _platforms.firstWhere((p) => p.name == v).id,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _link,
            onChanged: (_) => setState(() {}),
            maxLength: 300,
            autocorrect: false,
            keyboardType: TextInputType.url,
            style: Hue.body(14),
            decoration: tripInput(
              _platform == 'website' ? 'theirsite.com' : '@name or a link',
              label: _platform == 'website'
                  ? 'Their website'
                  : 'Their public profile',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            maxLength: 300,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(14),
            decoration: tripInput(
              'Best island guides I have seen',
              label: 'Why them? (optional)',
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error, style: Hue.body(13, color: Hue.warn)),
            ),
          const SizedBox(height: 14),
          HueButton('Refer them', busy: _busy, onPressed: ready ? _send : null),
          const SizedBox(height: 6),
          Text(
            'Only their public profile, please. No phone numbers or email addresses.',
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
        ],
        if (mine != null && mine.items.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(
            'Creators you referred',
            style: Hue.body(15, weight: FontWeight.w700),
          ),
          for (final r in mine.items)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.name,
                          style: Hue.body(14, weight: FontWeight.w600),
                        ),
                        Text(
                          r.stageWords,
                          style: Hue.body(
                            13,
                            color: r.stage == 'joined' ? Hue.green : Hue.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (r.stage == 'sent' || r.stage == 'contacted')
                    IconButton(
                      tooltip: 'Send ${r.name} the link',
                      icon: const Icon(
                        Icons.ios_share_rounded,
                        size: 20,
                        color: Hue.link,
                      ),
                      onPressed: () => _share(r.name, mine.shareUrl),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// The way in, on Me and beside the creators.
class ReferCard extends StatelessWidget {
  const ReferCard({super.key});

  @override
  Widget build(BuildContext context) => HueCard(
    onTap: () => showReferSheet(context),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Hue.brandSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.person_add_alt_1_rounded, color: Hue.link),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Refer a travel creator',
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              Text(
                'Someone whose trips belong here',
                style: Hue.body(13, color: Hue.muted),
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}
