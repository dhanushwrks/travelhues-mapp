import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import 'day_parts.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// Niya writes the days that have no words yet. Every line can be changed or
/// left out, and only what they keep is saved.
class JournalWriterScreen extends ConsumerStatefulWidget {
  const JournalWriterScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<JournalWriterScreen> createState() =>
      _JournalWriterScreenState();
}

class _JournalWriterScreenState extends ConsumerState<JournalWriterScreen> {
  final _memories = TextEditingController();
  final _lines = <int, TextEditingController>{};
  final _left = <int>{};
  JournalDraft? _draft;
  bool _busy = false;

  @override
  void dispose() {
    _memories.dispose();
    for (final c in _lines.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() => context.canPop()
      ? context.pop()
      : context.go('/trips/plan/${widget.planId}/journal');

  Future<void> _write() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final draft = await ref
          .read(plannerRepositoryProvider)
          .writeJournal(widget.planId, memories: _memories.text.trim());
      if (!mounted) return;
      for (final row in draft.days) {
        _lines[row.n] = TextEditingController(text: row.line);
      }
      setState(() => _draft = draft);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<int> get _kept => [
    for (final e in _lines.entries)
      if (!_left.contains(e.key) && e.value.text.trim().isNotEmpty) e.key,
  ];

  Future<void> _save() async {
    final kept = _kept;
    setState(() => _busy = true);
    try {
      final plan = ref.read(planProvider(widget.planId).notifier);
      for (final n in kept) {
        await plan.closeDay(n, {
          'line': _lines[n]!.text.trim(),
          'visited': const <String>[],
          'skipped': const <String>[],
          'moved': const <Object>[],
        });
        // If a later one fails, this one is not sent again.
        _left.add(n);
      }
      if (!mounted) return;
      hueToast(
        context,
        kept.length == 1 ? '1 day saved' : '${kept.length} days saved',
      );
      _back();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    if (plan == null) {
      return HuePage(
        back: true,
        onBack: _back,
        title: 'Write your journal',
        children: const [HueLoading(height: 220)],
      );
    }
    final draft = _draft;
    final kept = _kept.length;
    return HuePage(
      back: true,
      onBack: _back,
      title: draft == null ? 'Write your journal' : 'Read it through',
      sub: draft == null
          ? 'Niya, our AI, writes a few lines for each day'
          : 'Change anything. Only what you keep is saved',
      footer: draft == null
          ? HueButton(
              'Write my days',
              icon: Icons.auto_awesome_rounded,
              busy: _busy,
              onPressed: _write,
            )
          : draft.days.isEmpty
          ? HueButton('Back to the journal', onPressed: _back)
          : HueButton(
              kept == 1 ? 'Save 1 day' : 'Save $kept days',
              busy: _busy,
              onPressed: kept == 0 ? null : _save,
            ),
      children: draft == null ? _ask() : _read(plan, draft),
    );
  }

  List<Widget> _ask() => [
    Text(
      'It starts from what is on your days: places, stays, notes and the words under your photos. What you wrote yourself stays as it is.',
      style: Hue.body(15, color: Hue.ink2, height: 1.5),
    ),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HueSectionHeader('Anything you remember?'),
        const SizedBox(height: 8),
        _box(
          _memories,
          hint:
              'We missed the ferry on day 3 and found the best noodles while waiting',
          most: 1500,
          lines: 4,
        ),
        const SizedBox(height: 6),
        Text(
          'You can skip this, or tap the microphone and talk.',
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
      ],
    ),
  ];

  List<Widget> _read(PlanView plan, JournalDraft draft) {
    PlanDay? day(int n) => plan.days.where((d) => d.n == n).firstOrNull;
    return [
      if (draft.source == 'builtin')
        Text(
          'Niya is not available right now. These plain lines are something to start from.',
          style: Hue.body(14, color: Hue.warn, height: 1.45),
        ),
      if (draft.days.isEmpty)
        Text(
          draft.empty.isEmpty
              ? 'Every day has its words already.'
              : 'There is nothing on your days to write about yet. Add a place, a note or a photo first.',
          style: Hue.body(15, height: 1.5),
        ),
      for (final row in draft.days)
        _DayDraft(
          key: ValueKey('draft ${row.n}'),
          n: row.n,
          title: [
            day(row.n)?.label ?? '',
            day(row.n)?.where ?? '',
          ].where((e) => e.isNotEmpty).join(', '),
          on: !_left.contains(row.n),
          onKeep: (on) => setState(
            () => on ? _left.remove(row.n) : _left.add(row.n),
          ),
          child: _box(_lines[row.n]!, hint: 'Your words', most: 500, lines: 2),
        ),
      if (draft.days.isNotEmpty && draft.empty.isNotEmpty)
        Text(
          '${draft.empty.length == 1 ? 'Day ${draft.empty.first} is' : 'Days ${draft.empty.join(', ')} are'} left out: nothing is on ${draft.empty.length == 1 ? 'it' : 'them'} yet.',
          style: Hue.body(13, color: Hue.muted, height: 1.45),
        ),
    ];
  }

  Widget _box(
    TextEditingController controller, {
    required String hint,
    required int most,
    required int lines,
  }) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      controller: controller,
      maxLength: most,
      minLines: lines,
      maxLines: 8,
      onChanged: (_) => setState(() {}),
      textCapitalization: TextCapitalization.sentences,
      style: Hue.body(15, height: 1.45),
      decoration: InputDecoration(
        hintText: hint,
        hintMaxLines: 3,
        hintStyle: Hue.body(15, color: Hue.muted, height: 1.45),
        counterText: '',
        filled: true,
        fillColor: Hue.white,
        contentPadding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        border: border(Hue.line),
        enabledBorder: border(Hue.line),
        focusedBorder: border(Hue.link),
        suffixIcon: VoiceButton(
          controller: controller,
          maxLength: most,
          onChanged: () => setState(() {}),
        ),
      ),
    );
  }
}

class _DayDraft extends StatelessWidget {
  const _DayDraft({
    super.key,
    required this.n,
    required this.title,
    required this.on,
    required this.onKeep,
    required this.child,
  });
  final int n;
  final String title;
  final bool on;
  final ValueChanged<bool> onKeep;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          NumberDisc('$n'),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: Hue.body(16, weight: FontWeight.w700, height: 1.3),
            ),
          ),
          TextButton(
            onPressed: () => onKeep(!on),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(
              on ? 'Leave out' : 'Put back',
              style: Hue.body(13, weight: FontWeight.w600, color: Hue.link),
            ),
          ),
        ],
      ),
      if (on) ...[const SizedBox(height: 6), child],
    ],
  );
}
