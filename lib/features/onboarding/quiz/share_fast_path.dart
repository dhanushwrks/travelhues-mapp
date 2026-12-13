import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../shared/widgets/motion.dart';
import 'budget_presets.dart';
import 'onboarding_models.dart';
import 'onboarding_store.dart';
import 'quiz_widgets.dart';

/// Who and budget, asked while a shared reel or YouTube link is the trip.
class ShareFastPath extends ConsumerStatefulWidget {
  const ShareFastPath({super.key, required this.text});

  final String text;

  @override
  ConsumerState<ShareFastPath> createState() => _ShareFastPathState();
}

class _ShareFastPathState extends ConsumerState<ShareFastPath> {
  Companion? _companions;
  int? _partySize;
  BudgetSource? _source;
  BudgetBand? _band;
  int? _total;
  final _custom = TextEditingController();
  var _started = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_start);
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    final entry = entryForShare(widget.text);
    final current = ref.read(onboardingControllerProvider).asData?.value.answers ?? const OnboardingAnswers();
    await ref.read(onboardingControllerProvider.notifier).saveProgress(
          answers: current.copyWith(
            entry: entry,
            shareUrl: firstSharedUrl(widget.text),
            reachedDraft: false,
          ),
          questionIndex: 0,
          status: OnboardingStatus.inProgress,
        );
    final tracker = ref.read(onboardingTrackerProvider);
    await tracker.track(OnboardingEvents.started, step: 'share', props: {'entry': entry.wire});
    await tracker.track(OnboardingEvents.stepViewed, step: 'who', props: {'step_index': 0});
    await tracker.track(OnboardingEvents.stepViewed, step: 'budget', props: {'step_index': 1});
  }

  OnboardingAnswers _answers({required bool skipped}) {
    final base = ref.read(onboardingControllerProvider).asData?.value.answers ?? const OnboardingAnswers();
    return base.copyWith(
      entry: entryForShare(widget.text),
      shareUrl: firstSharedUrl(widget.text),
      companions: skipped ? null : _companions,
      partySize: skipped ? null : _partySize,
      budgetSource: skipped ? null : _source,
      budgetBand: skipped ? null : _band,
      budgetTotalInr: skipped ? null : _total,
      destinationUnsure: true,
      reachedDraft: true,
    );
  }

  Future<void> _finish({required bool skipped}) async {
    final answers = _answers(skipped: skipped);
    await ref.read(onboardingControllerProvider.notifier).markDraft(answers);
    final tracker = ref.read(onboardingTrackerProvider);
    if (skipped) {
      await tracker.track(OnboardingEvents.stepSkipped, step: 'who');
      await tracker.track(OnboardingEvents.stepSkipped, step: 'budget');
    } else {
      if (_companions != null) {
        await tracker.track(
          OnboardingEvents.stepAnswered,
          step: 'who',
          props: {'answer_bucket': _companions!.wire},
        );
      } else {
        await tracker.track(OnboardingEvents.stepSkipped, step: 'who');
      }
      await tracker.track(
        _source == null ? OnboardingEvents.stepSkipped : OnboardingEvents.stepAnswered,
        step: 'budget',
        props: {'answer_bucket': _source?.name ?? ''},
      );
    }
    if (!mounted) return;
    context.go('/onboarding/plan');
  }

  @override
  Widget build(BuildContext context) {
    final reel = classifyShare(widget.text) == ShareKind.reel;
    final party = resolvedPartySize(companions: _companions?.wire, partySize: _partySize);
    return Scaffold(
      body: AmbientBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                      children: [
                        Text(
                          reel ? 'Finding the places in this reel…' : 'Finding the places in this video…',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Two quick questions while that runs. Both can be skipped.',
                          style: TextStyle(color: ThColors.muted, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        _LinkCard(url: firstSharedUrl(widget.text)),
                        const SizedBox(height: 22),
                        const Text("Who's coming?", style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        const SizedBox(height: 10),
                        for (final companion in Companion.values)
                          SelectCard(
                            title: companion.label,
                            subtitle: companion.blurb,
                            selected: _companions == companion,
                            onTap: () => setState(() {
                              _companions = companion;
                              _partySize = companion.asksCount ? (_partySize ?? 4) : null;
                            }),
                          ),
                        if (_companions != null && _companions!.asksCount)
                          PartyStepper(
                            count: _partySize ?? 4,
                            onChanged: (count) => setState(() => _partySize = count),
                          ),
                        const SizedBox(height: 12),
                        const Text(
                          "What's your total budget for this trip?",
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'For everyone going, including flights and travel.',
                          style: TextStyle(color: ThColors.muted),
                        ),
                        const SizedBox(height: 12),
                        BudgetPicker(
                          days: 4,
                          party: party,
                          daysAssumed: true,
                          source: _source,
                          band: _band,
                          customController: _custom,
                          onPreset: (option) => setState(() {
                            _source = BudgetSource.preset;
                            _band = option.band;
                            _total = option.storedTotalInr;
                          }),
                          onNotSure: () => setState(() {
                            _source = BudgetSource.notSure;
                            _band = null;
                            _total = null;
                            _custom.clear();
                          }),
                          onCustomChanged: (amount) => setState(() {
                            _source = BudgetSource.custom;
                            _band = null;
                            _total = amount;
                          }),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                    child: Column(
                      children: [
                        PendingButton(
                          label: 'See my plan',
                          onPressed: () => _finish(skipped: false),
                        ),
                        TextButton(
                          onPressed: () => _finish(skipped: true),
                          child: const Text('Skip for now'),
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
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ThColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.movie_outlined, color: ThColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              url,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
