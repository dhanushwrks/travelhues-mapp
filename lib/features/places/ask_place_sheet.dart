import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import '../planner/ask_sheet.dart';
import '../planner/planner_repository.dart';
import '../planner/travel_booking.dart' show tripInput;
import 'place_page_models.dart';

/// What was asked about each page, kept while the app is open.
final askPlaceChatProvider =
    Provider.family<List<({bool me, String text})>, String>((ref, id) => []);

/// Niya about a place or a country, without a trip.
Future<void> showAskPlace(BuildContext context, GuidePage page) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Hue.ground,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(heightFactor: 0.86, child: _AskPlace(page)),
      ),
    );

class _AskPlace extends ConsumerStatefulWidget {
  const _AskPlace(this.page);
  final GuidePage page;

  @override
  ConsumerState<_AskPlace> createState() => _AskPlaceState();
}

class _AskPlaceState extends ConsumerState<_AskPlace> {
  final _text = TextEditingController();
  var _thinking = false;
  var _error = '';
  var _failed = '';

  GuidePage get _page => widget.page;
  List<({bool me, String text})> get _chat =>
      ref.read(askPlaceChatProvider('${_page.kind.name} ${_page.id}'));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(String raw, {bool again = false}) async {
    final text = raw.trim();
    if (text.isEmpty || _thinking) return;
    final chat = _chat;
    final before = again ? chat.sublist(0, chat.length - 1) : [...chat];
    setState(() {
      if (!again) chat.add((me: true, text: text));
      _text.clear();
      _thinking = true;
      _error = '';
    });
    try {
      final answer = await ref
          .read(plannerRepositoryProvider)
          .askGuide(
            _page.id,
            text,
            kind: _page.kind,
            history: before.length > 6
                ? before.sublist(before.length - 6)
                : before,
          );
      chat.add((me: false, text: answer));
      if (mounted) ref.invalidate(aiAllowanceProvider);
    } catch (e) {
      _error = hueError(e);
      _failed = askedOut(e) ? '' : text;
    }
    if (mounted) setState(() => _thinking = false);
  }

  List<String> get _ideas => _page.isCountry || _page.isState
      ? [
          'When is the best time to go to ${_page.name}?',
          'Which places suit a first trip?',
          'What is good for vegetarians?',
        ]
      : [
          'What should I not miss in ${_page.name}?',
          'Where should I stay the first time?',
          'What is good for vegetarians?',
          'Is it good with children?',
        ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
        child: Row(
          children: [
            const NiyaMark(size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Niya', style: Hue.display(21)),
                  Text(
                    'An AI assistant. Ask about ${_page.name}',
                    style: Hue.body(12, color: Hue.muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, color: Hue.ink),
            ),
          ],
        ),
      ),
      Expanded(
        // Reversed: the newest stays above the keyboard.
        child: ListView(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          children: [
            if (_error.isNotEmpty) _problem(),
            if (_thinking)
              const NiyaBubble(
                me: false,
                child: NiyaThinking(text: 'Reading the guide'),
              ),
            for (final m in _chat.reversed)
              NiyaBubble(
                me: m.me,
                child: Text(
                  m.text,
                  style: Hue.body(
                    15,
                    height: 1.5,
                    color: m.me ? Colors.white : Hue.ink,
                  ),
                ),
              ),
            if (_chat.isEmpty)
              for (final q in _ideas.reversed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: HueCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    onTap: () => _send(q),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            q,
                            style: Hue.body(14, weight: FontWeight.w600),
                          ),
                        ),
                        const Icon(
                          Icons.arrow_outward_rounded,
                          size: 18,
                          color: Hue.muted,
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: TextField(
            controller: _text,
            minLines: 1,
            maxLines: 4,
            maxLength: 600,
            textInputAction: TextInputAction.send,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: _send,
            onChanged: (_) => setState(() {}),
            style: Hue.body(14),
            decoration: tripInput('Ask about ${_page.name}').copyWith(
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VoiceButton(
                    controller: _text,
                    maxLength: 600,
                    onChanged: () => setState(() {}),
                  ),
                  IconButton(
                    tooltip: 'Send',
                    onPressed: _thinking || _text.text.trim().isEmpty
                        ? null
                        : () => _send(_text.text),
                    icon: Icon(
                      Icons.arrow_upward_rounded,
                      color: _thinking || _text.text.trim().isEmpty
                          ? Hue.faint
                          : Hue.green,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _problem() => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            _error,
            style: Hue.body(13, color: Hue.warn, height: 1.4),
          ),
        ),
        if (_failed.isNotEmpty)
          TextButton(
            onPressed: () => _send(_failed, again: true),
            child: Text(
              'Try again',
              style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
            ),
          ),
      ],
    ),
  );
}
