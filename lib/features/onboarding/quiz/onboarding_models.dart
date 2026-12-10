import 'budget_presets.dart';

/// The six question screens. Welcome and the draft plan are not in this list,
/// so a progress bar built from it stays honest.
enum OnboardingQuestion { whereNext, when, who, budget, love, pace }

extension OnboardingQuestionCopy on OnboardingQuestion {
  int get index => OnboardingQuestion.values.indexOf(this);

  String get analyticsStep => switch (this) {
        OnboardingQuestion.whereNext => 'destination',
        OnboardingQuestion.when => 'when',
        OnboardingQuestion.who => 'who',
        OnboardingQuestion.budget => 'budget',
        OnboardingQuestion.love => 'interests',
        OnboardingQuestion.pace => 'pace',
      };
}

enum DatePrecision { exact, month, flexible, unknown }

enum Companion { solo, partner, friends, family, familyKids }

extension CompanionWire on Companion {
  String get wire => switch (this) {
        Companion.solo => 'solo',
        Companion.partner => 'partner',
        Companion.friends => 'friends',
        Companion.family => 'family',
        Companion.familyKids => 'family_kids',
      };

  String get label => switch (this) {
        Companion.solo => 'Solo',
        Companion.partner => 'Partner',
        Companion.friends => 'Friends',
        Companion.family => 'Family',
        Companion.familyKids => 'Family with kids',
      };

  String get blurb => switch (this) {
        Companion.solo => 'Just me',
        Companion.partner => 'Two of us',
        Companion.friends => 'A group of friends',
        Companion.family => 'Family',
        Companion.familyKids => 'Kids are coming',
      };

  bool get asksCount =>
      this == Companion.friends || this == Companion.family || this == Companion.familyKids;

  static Companion? parse(String? raw) => switch (raw) {
        'solo' => Companion.solo,
        'partner' => Companion.partner,
        'friends' => Companion.friends,
        'family' => Companion.family,
        'family_kids' => Companion.familyKids,
        _ => null,
      };
}

enum Pace { slow, balanced, packed }

extension PaceCopy on Pace {
  String get label => switch (this) {
        Pace.slow => 'Slow',
        Pace.balanced => 'Balanced',
        Pace.packed => 'Packed',
      };

  String get blurb => switch (this) {
        Pace.slow => '2–3 stops a day',
        Pace.balanced => '4–5 stops a day',
        Pace.packed => '6 or more stops a day',
      };

  /// Stops placed on each draft day.
  int get stops => switch (this) {
        Pace.slow => 3,
        Pace.balanced => 4,
        Pace.packed => 6,
      };

  static Pace? parse(String? raw) => switch (raw) {
        'slow' => Pace.slow,
        'balanced' => Pace.balanced,
        'packed' => Pace.packed,
        _ => null,
      };
}

enum OnboardingEntry { organic, shareReel, shareYoutube, invite }

extension OnboardingEntryWire on OnboardingEntry {
  String get wire => switch (this) {
        OnboardingEntry.organic => 'organic',
        OnboardingEntry.shareReel => 'share_reel',
        OnboardingEntry.shareYoutube => 'share_youtube',
        OnboardingEntry.invite => 'invite',
      };

  static OnboardingEntry parse(String? raw) => switch (raw) {
        'share_reel' => OnboardingEntry.shareReel,
        'share_youtube' => OnboardingEntry.shareYoutube,
        'invite' => OnboardingEntry.invite,
        _ => OnboardingEntry.organic,
      };
}

enum OnboardingStatus { notStarted, inProgress, completed, skipped }

extension OnboardingStatusWire on OnboardingStatus {
  String get wire => switch (this) {
        OnboardingStatus.notStarted => 'not_started',
        OnboardingStatus.inProgress => 'in_progress',
        OnboardingStatus.completed => 'completed',
        OnboardingStatus.skipped => 'skipped',
      };

  bool get finished =>
      this == OnboardingStatus.completed || this == OnboardingStatus.skipped;

  static OnboardingStatus parse(String? raw) => switch (raw) {
        'in_progress' => OnboardingStatus.inProgress,
        'completed' => OnboardingStatus.completed,
        'skipped' => OnboardingStatus.skipped,
        _ => OnboardingStatus.notStarted,
      };
}

/// Why someone is signing in, so a new Google account can reach the quiz
/// and a save from the draft plan can come back to that plan.
enum AuthPurpose { signIn, newTraveler, saveTrip }

extension AuthPurposeWire on AuthPurpose {
  String get wire => switch (this) {
        AuthPurpose.signIn => 'sign_in',
        AuthPurpose.newTraveler => 'new_traveler',
        AuthPurpose.saveTrip => 'save_trip',
      };

  static AuthPurpose parse(String? raw) => switch (raw) {
        'new_traveler' => AuthPurpose.newTraveler,
        'save_trip' => AuthPurpose.saveTrip,
        _ => AuthPurpose.signIn,
      };
}

const onboardingInterestLimit = 5;

/// The twelve profile hobbies, plus four the quiz adds.
const onboardingInterests = [
  'Food',
  'Temples',
  'Markets',
  'Walking',
  'Boats',
  'Photography',
  'Hiking',
  'Cafes',
  'Beaches',
  'Road trips',
  'Heritage',
  'Wildlife',
  'Nightlife',
  'Nature',
  'Adventure',
  'Café hopping',
];

/// Adds or removes an interest, never past [onboardingInterestLimit].
List<String> toggleInterest(List<String> current, String interest) {
  final has = current.any((item) => item.toLowerCase() == interest.toLowerCase());
  if (has) {
    return current.where((item) => item.toLowerCase() != interest.toLowerCase()).toList();
  }
  if (current.length >= onboardingInterestLimit) return current;
  return [...current, interest];
}

class _Unset {
  const _Unset();
}

const _unset = _Unset();

/// Answers collected before an account exists. Stored as JSON on the device.
class OnboardingAnswers {
  const OnboardingAnswers({
    this.destinationName,
    this.destinationCountry,
    this.lat,
    this.lng,
    this.destinationUnsure = false,
    this.datePrecision = DatePrecision.unknown,
    this.start,
    this.end,
    this.targetMonth = '',
    this.companions,
    this.partySize,
    this.budgetSource,
    this.budgetBand,
    this.budgetTotalInr,
    this.interests = const [],
    this.pace,
    this.homeAirport,
    this.entry = OnboardingEntry.organic,
    this.shareUrl = '',
    this.reachedDraft = false,
  });

  final String? destinationName;
  final String? destinationCountry;
  final double? lat;
  final double? lng;
  final bool destinationUnsure;
  final DatePrecision datePrecision;
  final DateTime? start;
  final DateTime? end;
  final String targetMonth;
  final Companion? companions;
  final int? partySize;
  final BudgetSource? budgetSource;
  final BudgetBand? budgetBand;
  final int? budgetTotalInr;
  final List<String> interests;
  final Pace? pace;
  final String? homeAirport;
  final OnboardingEntry entry;
  final String shareUrl;
  final bool reachedDraft;

  int get days => resolvedTripDays(
        datePrecision: datePrecision.name,
        start: start,
        end: end,
      );

  bool get daysAssumed => tripDaysAssumed(
        datePrecision: datePrecision.name,
        start: start,
        end: end,
      );

  int get party => resolvedPartySize(
        companions: companions?.wire,
        partySize: partySize,
      );

  bool get hasDestination =>
      !destinationUnsure && (destinationName?.trim().isNotEmpty ?? false);

  OnboardingAnswers copyWith({
    Object? destinationName = _unset,
    Object? destinationCountry = _unset,
    Object? lat = _unset,
    Object? lng = _unset,
    bool? destinationUnsure,
    DatePrecision? datePrecision,
    Object? start = _unset,
    Object? end = _unset,
    String? targetMonth,
    Object? companions = _unset,
    Object? partySize = _unset,
    Object? budgetSource = _unset,
    Object? budgetBand = _unset,
    Object? budgetTotalInr = _unset,
    List<String>? interests,
    Object? pace = _unset,
    Object? homeAirport = _unset,
    OnboardingEntry? entry,
    String? shareUrl,
    bool? reachedDraft,
  }) {
    return OnboardingAnswers(
      destinationName: destinationName is _Unset ? this.destinationName : destinationName as String?,
      destinationCountry:
          destinationCountry is _Unset ? this.destinationCountry : destinationCountry as String?,
      lat: lat is _Unset ? this.lat : lat as double?,
      lng: lng is _Unset ? this.lng : lng as double?,
      destinationUnsure: destinationUnsure ?? this.destinationUnsure,
      datePrecision: datePrecision ?? this.datePrecision,
      start: start is _Unset ? this.start : start as DateTime?,
      end: end is _Unset ? this.end : end as DateTime?,
      targetMonth: targetMonth ?? this.targetMonth,
      companions: companions is _Unset ? this.companions : companions as Companion?,
      partySize: partySize is _Unset ? this.partySize : partySize as int?,
      budgetSource: budgetSource is _Unset ? this.budgetSource : budgetSource as BudgetSource?,
      budgetBand: budgetBand is _Unset ? this.budgetBand : budgetBand as BudgetBand?,
      budgetTotalInr: budgetTotalInr is _Unset ? this.budgetTotalInr : budgetTotalInr as int?,
      interests: interests ?? this.interests,
      pace: pace is _Unset ? this.pace : pace as Pace?,
      homeAirport: homeAirport is _Unset ? this.homeAirport : homeAirport as String?,
      entry: entry ?? this.entry,
      shareUrl: shareUrl ?? this.shareUrl,
      reachedDraft: reachedDraft ?? this.reachedDraft,
    );
  }

  /// Drops whatever this question had recorded, for a Skip tap.
  OnboardingAnswers cleared(OnboardingQuestion question) {
    return switch (question) {
      OnboardingQuestion.whereNext => copyWith(
          destinationName: null,
          destinationCountry: null,
          lat: null,
          lng: null,
          destinationUnsure: false,
        ),
      OnboardingQuestion.when => copyWith(
          datePrecision: DatePrecision.unknown,
          start: null,
          end: null,
          targetMonth: '',
        ),
      OnboardingQuestion.who => copyWith(companions: null, partySize: null),
      OnboardingQuestion.budget => copyWith(
          budgetSource: null,
          budgetBand: null,
          budgetTotalInr: null,
        ),
      OnboardingQuestion.love => copyWith(interests: const []),
      OnboardingQuestion.pace => copyWith(pace: null, homeAirport: null),
    };
  }

  Map<String, dynamic> toJson() => {
        'destinationName': destinationName,
        'destinationCountry': destinationCountry,
        'lat': lat,
        'lng': lng,
        'destinationUnsure': destinationUnsure,
        'datePrecision': datePrecision.name,
        'start': start == null ? null : _iso(start!),
        'end': end == null ? null : _iso(end!),
        'targetMonth': targetMonth,
        'companions': companions?.wire,
        'partySize': partySize,
        'budgetSource': budgetSource?.name,
        'budgetBand': budgetBand?.name,
        'budgetTotalInr': budgetTotalInr,
        'interests': interests,
        'pace': pace?.name,
        'homeAirport': homeAirport,
        'entry': entry.wire,
        'shareUrl': shareUrl,
        'reachedDraft': reachedDraft,
      };

  factory OnboardingAnswers.fromJson(Map<String, dynamic> json) {
    DateTime? day(Object? raw) {
      if (raw is! String || raw.isEmpty) return null;
      return DateTime.tryParse(raw);
    }

    final interests = (json['interests'] as List?)?.map((item) => '$item').toList() ?? const <String>[];
    return OnboardingAnswers(
      destinationName: json['destinationName'] as String?,
      destinationCountry: json['destinationCountry'] as String?,
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      destinationUnsure: json['destinationUnsure'] as bool? ?? false,
      datePrecision: DatePrecision.values.asNameMap()[json['datePrecision'] as String?] ??
          DatePrecision.unknown,
      start: day(json['start']),
      end: day(json['end']),
      targetMonth: json['targetMonth'] as String? ?? '',
      companions: CompanionWire.parse(json['companions'] as String?),
      partySize: (json['partySize'] as num?)?.toInt(),
      budgetSource: BudgetSource.values.asNameMap()[json['budgetSource'] as String?],
      budgetBand: BudgetBand.values.asNameMap()[json['budgetBand'] as String?],
      budgetTotalInr: (json['budgetTotalInr'] as num?)?.toInt(),
      interests: interests,
      pace: PaceCopy.parse(json['pace'] as String?),
      homeAirport: json['homeAirport'] as String?,
      entry: OnboardingEntryWire.parse(json['entry'] as String?),
      shareUrl: json['shareUrl'] as String? ?? '',
      reachedDraft: json['reachedDraft'] as bool? ?? false,
    );
  }
}

String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// Where a quiz step landed: still on a question, or ready for the draft.
class QuizStepResult {
  const QuizStepResult.advanced(this.progress)
      : finished = false,
        needsAnswer = false,
        finishedAnswers = null;

  const QuizStepResult.finished(this.finishedAnswers)
      : progress = null,
        finished = true,
        needsAnswer = false;

  const QuizStepResult.needsAnswer(this.progress)
      : finished = false,
        needsAnswer = true,
        finishedAnswers = null;

  final QuizProgress? progress;
  final bool finished;
  final bool needsAnswer;
  final OnboardingAnswers? finishedAnswers;
}

/// Immutable quiz cursor. Tests drive this directly; the screen persists it.
class QuizProgress {
  const QuizProgress({
    this.question = OnboardingQuestion.whereNext,
    this.answers = const OnboardingAnswers(),
    this.skipped = const {},
  });

  final OnboardingQuestion question;
  final OnboardingAnswers answers;
  final Set<OnboardingQuestion> skipped;

  static const questionCount = 6;

  int get index => question.index;
  bool get isLast => question == OnboardingQuestion.pace;

  bool get hasAnswer => switch (question) {
        OnboardingQuestion.whereNext =>
          answers.destinationUnsure || answers.hasDestination,
        OnboardingQuestion.when => _whenAnswered(answers),
        OnboardingQuestion.who => answers.companions != null,
        OnboardingQuestion.budget => _budgetAnswered(answers),
        OnboardingQuestion.love => answers.interests.isNotEmpty,
        OnboardingQuestion.pace =>
          answers.pace != null || (answers.homeAirport?.isNotEmpty ?? false),
      };

  String get answerBucket => switch (question) {
        OnboardingQuestion.whereNext =>
          answers.destinationUnsure ? 'not_sure' : (answers.destinationName ?? ''),
        OnboardingQuestion.when => answers.datePrecision.name,
        OnboardingQuestion.who => answers.companions?.wire ?? '',
        OnboardingQuestion.budget => switch (answers.budgetSource) {
            BudgetSource.preset => answers.budgetBand?.name ?? 'preset',
            BudgetSource.custom => 'custom',
            BudgetSource.notSure => 'not_sure',
            null => '',
          },
        OnboardingQuestion.love => '${answers.interests.length}',
        OnboardingQuestion.pace => answers.pace?.name ?? answers.homeAirport ?? '',
      };

  QuizProgress withAnswers(OnboardingAnswers next) => QuizProgress(
        question: question,
        answers: next,
        skipped: skipped,
      );

  QuizProgress? back() {
    if (index == 0) return null;
    return QuizProgress(
      question: OnboardingQuestion.values[index - 1],
      answers: answers,
      skipped: skipped,
    );
  }

  QuizStepResult skip() {
    final cleared = answers.cleared(question);
    final nextSkipped = {...skipped, question};
    if (isLast) return QuizStepResult.finished(cleared);
    return QuizStepResult.advanced(
      QuizProgress(
        question: OnboardingQuestion.values[index + 1],
        answers: cleared,
        skipped: nextSkipped,
      ),
    );
  }

  QuizStepResult advance() {
    if (!hasAnswer) return QuizStepResult.needsAnswer(this);
    if (isLast) return QuizStepResult.finished(answers);
    return QuizStepResult.advanced(
      QuizProgress(
        question: OnboardingQuestion.values[index + 1],
        answers: answers,
        skipped: skipped,
      ),
    );
  }
}

bool _whenAnswered(OnboardingAnswers answers) {
  return switch (answers.datePrecision) {
    DatePrecision.flexible => true,
    DatePrecision.month => RegExp(r'^\d{4}-\d{2}$').hasMatch(answers.targetMonth),
    DatePrecision.exact => answers.start != null && answers.end != null,
    DatePrecision.unknown => false,
  };
}

bool _budgetAnswered(OnboardingAnswers answers) {
  return switch (answers.budgetSource) {
    BudgetSource.notSure => true,
    BudgetSource.preset => answers.budgetBand != null,
    BudgetSource.custom => (answers.budgetTotalInr ?? 0) > 0,
    null => false,
  };
}

/// Next twelve calendar months, starting from the month that contains [from].
List<DateTime> upcomingMonths(DateTime from, {int count = 12}) {
  return [
    for (var i = 0; i < count; i++) DateTime(from.year, from.month + i, 1),
  ];
}

String monthKey(DateTime month) =>
    '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';

/// Instagram reels and YouTube links take the fast path. Anything else does not.
enum ShareKind { reel, youtube, other }

ShareKind classifyShare(String text) {
  final match = RegExp(r'https?://\S+').firstMatch(text.trim());
  final raw = match?.group(0) ?? text.trim();
  final uri = Uri.tryParse(raw);
  if (uri == null) return ShareKind.other;
  var host = uri.host.toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);
  if (host == 'youtu.be' || host == 'youtube.com' || host.endsWith('.youtube.com')) {
    return ShareKind.youtube;
  }
  if (host == 'instagram.com' || host.endsWith('.instagram.com')) return ShareKind.reel;
  return ShareKind.other;
}

bool isVideoShare(String text) {
  final kind = classifyShare(text);
  return kind == ShareKind.reel || kind == ShareKind.youtube;
}

OnboardingEntry entryForShare(String text) => switch (classifyShare(text)) {
      ShareKind.reel => OnboardingEntry.shareReel,
      ShareKind.youtube => OnboardingEntry.shareYoutube,
      ShareKind.other => OnboardingEntry.organic,
    };

/// First http(s) URL in shared text, or the trimmed text when there is none.
String firstSharedUrl(String text) {
  final match = RegExp(r'https?://\S+').firstMatch(text);
  final url = match?.group(0) ?? text.trim();
  return url.replaceAll(RegExp(r'[)\].,]+$'), '');
}
