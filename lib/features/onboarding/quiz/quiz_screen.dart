import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../trips/place_search.dart';
import '../onboarding_kit.dart';
import 'budget_presets.dart';
import 'draft_loader.dart';
import 'onboarding_models.dart';
import 'onboarding_store.dart';
import 'quiz_widgets.dart';

/// Six skippable questions. Guests can finish them before they have an account.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, this.tweak = false});

  /// Opened from "Tweak answers" on the draft, so a finished quiz starts over
  /// at the first question instead of jumping back to the plan.
  final bool tweak;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  QuizProgress? _progress;
  var _error = '';
  var _stepStarted = DateTime.now();
  final _customBudget = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(_restore);
  }

  @override
  void dispose() {
    _customBudget.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final record = await ref.read(onboardingControllerProvider.future);
    if (!mounted) return;
    if (record.answers.reachedDraft && !widget.tweak) {
      context.go('/onboarding/plan');
      return;
    }
    final index = widget.tweak ? 0 : record.questionIndex;
    final question = OnboardingQuestion.values[index.clamp(0, OnboardingQuestion.values.length - 1)];
    final answers = widget.tweak ? record.answers.copyWith(reachedDraft: false) : record.answers;
    setState(() {
      _progress = QuizProgress(question: question, answers: answers);
      _stepStarted = DateTime.now();
      final total = answers.budgetTotalInr;
      if (answers.budgetSource == BudgetSource.custom && total != null) {
        _customBudget.text = '$total';
      }
    });
    await _viewed(question);
  }

  QuizProgress? get _quiz => _progress;

  Future<void> _persist(QuizProgress progress) async {
    await ref.read(onboardingControllerProvider.notifier).saveProgress(
          answers: progress.answers,
          questionIndex: progress.index,
        );
  }

  Future<void> _viewed(OnboardingQuestion question) {
    return ref.read(onboardingTrackerProvider).track(
      OnboardingEvents.stepViewed,
      step: question.analyticsStep,
      props: {'step_index': question.index},
    );
  }

  int _secondsOnStep() {
    final seconds = DateTime.now().difference(_stepStarted).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  Future<void> _back() async {
    final quiz = _quiz;
    if (quiz == null) return;
    final previous = quiz.back();
    if (previous == null) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/intro');
      }
      return;
    }
    setState(() {
      _progress = previous;
      _error = '';
      _stepStarted = DateTime.now();
    });
    await _persist(previous);
    await _viewed(previous.question);
  }

  Future<void> _skip() async {
    final quiz = _quiz;
    if (quiz == null) return;
    final step = quiz.question.analyticsStep;
    await ref.read(onboardingTrackerProvider).track(OnboardingEvents.stepSkipped, step: step);
    final result = quiz.skip();
    await _apply(result);
  }

  Future<void> _continue() async {
    final quiz = _quiz;
    if (quiz == null) return;
    final result = quiz.advance();
    if (result.needsAnswer) {
      setState(() => _error = 'Choose one, or skip for now');
      return;
    }
    await ref.read(onboardingTrackerProvider).track(
      OnboardingEvents.stepAnswered,
      step: quiz.question.analyticsStep,
      props: {
        'answer_bucket': quiz.answerBucket,
        'seconds_on_step': _secondsOnStep(),
      },
    );
    await _apply(result);
  }

  Future<void> _apply(QuizStepResult result) async {
    if (result.finished) {
      final answers = result.finishedAnswers ?? const OnboardingAnswers();
      await ref.read(onboardingControllerProvider.notifier).markDraft(answers);
      await ref.read(onboardingTrackerProvider).track(
        OnboardingEvents.completed,
        step: 'aha',
      );
      if (!mounted) return;
      context.go('/onboarding/plan');
      return;
    }
    final next = result.progress;
    if (next == null) return;
    setState(() {
      _progress = next;
      _error = '';
      _stepStarted = DateTime.now();
    });
    await _persist(next);
    await _viewed(next.question);
  }

  void _edit(OnboardingAnswers answers) {
    final quiz = _quiz;
    if (quiz == null) return;
    setState(() {
      _progress = quiz.withAnswers(answers);
      _error = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final quiz = _progress;
    if (quiz == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final screen = _screen(quiz);
    return OnboardingFrame(
      step: quiz.index,
      total: QuizProgress.questionCount,
      title: screen.title,
      lead: screen.lead,
      onBack: _back,
      onContinue: _continue,
      continueLabel: quiz.isLast ? 'See my plan' : 'Continue',
      onSkip: _skip,
      error: _error,
      child: screen.body,
    );
  }

  ({String title, String lead, Widget body}) _screen(QuizProgress quiz) {
    final answers = quiz.answers;
    return switch (quiz.question) {
      OnboardingQuestion.whereNext => (
          title: "Where's your next trip?",
          lead: 'Pick a place, search, or say you are not sure yet.',
          body: _WhereStep(
            answers: answers,
            onChanged: _edit,
          ),
        ),
      OnboardingQuestion.when => (
          title: 'When are you going?',
          lead: 'Exact dates, a month, or leave it flexible.',
          body: _WhenStep(answers: answers, onChanged: _edit),
        ),
      OnboardingQuestion.who => (
          title: "Who's coming along?",
          lead: 'This sets the pace, the places, and how the trip is split.',
          body: _WhoStep(answers: answers, onChanged: _edit),
        ),
      OnboardingQuestion.budget => (
          title: "What's your total budget for this trip?",
          lead: 'For everyone going, including flights and travel.',
          body: BudgetPicker(
            days: answers.days,
            party: answers.party,
            daysAssumed: answers.daysAssumed,
            source: answers.budgetSource,
            band: answers.budgetBand,
            customController: _customBudget,
            onPreset: (option) => _edit(
              answers.copyWith(
                budgetSource: BudgetSource.preset,
                budgetBand: option.band,
                budgetTotalInr: option.storedTotalInr,
              ),
            ),
            onNotSure: () {
              _customBudget.clear();
              _edit(
                answers.copyWith(
                  budgetSource: BudgetSource.notSure,
                  budgetBand: null,
                  budgetTotalInr: null,
                ),
              );
            },
            onCustomChanged: (amount) => _edit(
              answers.copyWith(
                budgetSource: BudgetSource.custom,
                budgetBand: null,
                budgetTotalInr: amount,
              ),
            ),
          ),
        ),
      OnboardingQuestion.love => (
          title: 'What do you go for on a trip?',
          lead: 'Pick up to 5.',
          body: AnswerChips(
            labels: onboardingInterests,
            selected: (label) =>
                answers.interests.any((item) => item.toLowerCase() == label.toLowerCase()),
            onTap: (label) => _edit(answers.copyWith(interests: toggleInterest(answers.interests, label))),
          ),
        ),
      OnboardingQuestion.pace => (
          title: 'How do you like your days?',
          lead: 'And where are you flying from?',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final pace in Pace.values)
                SelectCard(
                  title: pace.label,
                  subtitle: pace.blurb,
                  selected: answers.pace == pace,
                  onTap: () => _edit(answers.copyWith(pace: pace)),
                ),
              const SizedBox(height: 8),
              const Text('Where are you flying from?', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              AirportChoices(
                selected: answers.homeAirport ?? '',
                onSelected: (code) => _edit(answers.copyWith(homeAirport: code.isEmpty ? null : code)),
              ),
            ],
          ),
        ),
    };
  }
}

class _WhereStep extends ConsumerWidget {
  const _WhereStep({required this.answers, required this.onChanged});

  final OnboardingAnswers answers;
  final ValueChanged<OnboardingAnswers> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations = ref.watch(onboardingDestinationsProvider);
    final chips = destinations.asData?.value ?? const <DestinationChoice>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chips.isNotEmpty) ...[
          AnswerChips(
            labels: [for (final chip in chips) chip.name],
            selected: (label) =>
                !answers.destinationUnsure && answers.destinationName?.toLowerCase() == label.toLowerCase(),
            onTap: (label) {
              final match = chips.where((chip) => chip.name == label).firstOrNull;
              if (match == null) return;
              onChanged(
                answers.copyWith(
                  destinationName: match.name,
                  destinationCountry: match.country,
                  lat: match.lat,
                  lng: match.lng,
                  destinationUnsure: false,
                ),
              );
            },
          ),
          const SizedBox(height: 16),
        ],
        PlaceSearchField(
          hint: 'Search a city or region',
          onPlace: (place) => onChanged(
            answers.copyWith(
              destinationName: place.name,
              destinationCountry: place.country,
              lat: place.lat,
              lng: place.lng,
              destinationUnsure: false,
            ),
          ),
        ),
        if (answers.hasDestination)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Going to ${answers.destinationName}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        const SizedBox(height: 12),
        SelectCard(
          title: 'Not sure yet',
          subtitle: 'We will suggest places from what you love',
          selected: answers.destinationUnsure,
          onTap: () => onChanged(
            answers.copyWith(
              destinationName: null,
              destinationCountry: null,
              lat: null,
              lng: null,
              destinationUnsure: true,
            ),
          ),
        ),
      ],
    );
  }
}

class _WhenStep extends StatelessWidget {
  const _WhenStep({required this.answers, required this.onChanged});

  final OnboardingAnswers answers;
  final ValueChanged<OnboardingAnswers> onChanged;

  @override
  Widget build(BuildContext context) {
    final months = upcomingMonths(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnswerChips(
          labels: const ['Exact dates', 'A month', 'Flexible'],
          selected: (label) => switch (answers.datePrecision) {
            DatePrecision.exact => label == 'Exact dates',
            DatePrecision.month => label == 'A month',
            DatePrecision.flexible => label == 'Flexible',
            DatePrecision.unknown => false,
          },
          onTap: (label) {
            final precision = switch (label) {
              'Exact dates' => DatePrecision.exact,
              'A month' => DatePrecision.month,
              _ => DatePrecision.flexible,
            };
            onChanged(
              answers.copyWith(
                datePrecision: precision,
                start: precision == DatePrecision.exact ? answers.start : null,
                end: precision == DatePrecision.exact ? answers.end : null,
                targetMonth: precision == DatePrecision.month ? answers.targetMonth : '',
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        if (answers.datePrecision == DatePrecision.month)
          AnswerChips(
            labels: [for (final month in months) _monthLabel(month)],
            selected: (label) {
              final month = months.where((item) => _monthLabel(item) == label).firstOrNull;
              return month != null && answers.targetMonth == monthKey(month);
            },
            onTap: (label) {
              final month = months.firstWhere((item) => _monthLabel(item) == label);
              onChanged(answers.copyWith(datePrecision: DatePrecision.month, targetMonth: monthKey(month)));
            },
          ),
        if (answers.datePrecision == DatePrecision.exact)
          SelectCard(
            title: answers.start == null || answers.end == null
                ? 'Choose dates'
                : '${_pretty(answers.start!)} – ${_pretty(answers.end!)}',
            subtitle: 'Trip length sets the budget chips',
            selected: answers.start != null && answers.end != null,
            onTap: () async {
              final now = DateTime.now();
              final range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(now.year, now.month, now.day),
                lastDate: DateTime(now.year + 3),
                initialDateRange: answers.start != null && answers.end != null
                    ? DateTimeRange(start: answers.start!, end: answers.end!)
                    : null,
                helpText: 'When are you going?',
              );
              if (range == null) return;
              onChanged(
                answers.copyWith(
                  datePrecision: DatePrecision.exact,
                  start: DateTime(range.start.year, range.start.month, range.start.day),
                  end: DateTime(range.end.year, range.end.month, range.end.day),
                  targetMonth: '',
                ),
              );
            },
          ),
        if (answers.datePrecision == DatePrecision.flexible)
          const Text(
            'Flexible keeps the plan at 4 days until you pick dates.',
            style: TextStyle(color: ThColors.muted),
          ),
      ],
    );
  }
}

class _WhoStep extends StatelessWidget {
  const _WhoStep({required this.answers, required this.onChanged});

  final OnboardingAnswers answers;
  final ValueChanged<OnboardingAnswers> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final companion in Companion.values)
          SelectCard(
            title: companion.label,
            subtitle: companion.blurb,
            selected: answers.companions == companion,
            onTap: () {
              final count = companion.asksCount ? (answers.partySize ?? _defaultCount(companion)) : null;
              onChanged(answers.copyWith(companions: companion, partySize: count));
            },
          ),
        if (answers.companions != null && answers.companions!.asksCount)
          PartyStepper(
            count: answers.partySize ?? _defaultCount(answers.companions!),
            onChanged: (count) => onChanged(answers.copyWith(partySize: count)),
          ),
      ],
    );
  }
}

int _defaultCount(Companion companion) => switch (companion) {
      Companion.friends || Companion.family || Companion.familyKids => 4,
      Companion.partner => 2,
      Companion.solo => 1,
    };

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _monthLabel(DateTime month) => '${_monthNames[month.month - 1]} ${month.year}';

String _pretty(DateTime day) => '${day.day} ${_monthNames[day.month - 1]}';
