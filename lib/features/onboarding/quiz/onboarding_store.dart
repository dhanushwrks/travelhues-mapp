import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/session_controller.dart';
import 'onboarding_models.dart';

const onboardingStorageKey = 'th_onboarding_v1';
const onboardingEventsKey = 'th_onboarding_events';

/// Same install id the push registration uses, so events match the device
/// before anyone has an account.
const installIdKey = 'travelhues.push.install';

class OnboardingEvent {
  const OnboardingEvent({
    required this.name,
    required this.step,
    required this.installId,
    required this.entry,
    required this.at,
    this.props = const {},
  });

  final String name;
  final String step;
  final String installId;
  final String entry;
  final DateTime at;
  final Map<String, Object?> props;

  Map<String, dynamic> toJson() => {
        'name': name,
        'step': step,
        'installId': installId,
        'entry': entry,
        'at': at.toUtc().toIso8601String(),
        'props': props,
      };

  factory OnboardingEvent.fromJson(Map<String, dynamic> json) {
    final props = json['props'];
    return OnboardingEvent(
      name: json['name'] as String? ?? '',
      step: json['step'] as String? ?? '',
      installId: json['installId'] as String? ?? '',
      entry: json['entry'] as String? ?? 'organic',
      at: DateTime.tryParse(json['at'] as String? ?? '')?.toUtc() ?? DateTime.now().toUtc(),
      props: props is Map ? props.map((key, value) => MapEntry('$key', value)) : const {},
    );
  }
}

/// Names the product measures. No third-party analytics SDK.
class OnboardingEvents {
  static const started = 'onboarding_started';
  static const stepViewed = 'onboarding_step_viewed';
  static const stepAnswered = 'onboarding_step_completed';
  static const stepSkipped = 'onboarding_step_skipped';
  static const completed = 'onboarding_completed';
  static const draftViewed = 'onboarding_aha_viewed';
  static const saved = 'onboarding_plan_saved';
}

abstract class OnboardingAnalytics {
  Future<void> track(OnboardingEvent event);
  Future<List<OnboardingEvent>> readLocal();
}

/// Appends events on the device. [remote] runs only when a caller has already
/// found a real onboarding_events table; failures stay on the device.
class LocalOnboardingAnalytics implements OnboardingAnalytics {
  LocalOnboardingAnalytics(this._storage, {this.remote, this.maxEvents = 200});

  final FlutterSecureStorage _storage;
  final Future<void> Function(OnboardingEvent event)? remote;
  final int maxEvents;

  @override
  Future<void> track(OnboardingEvent event) async {
    final existing = await readLocal();
    final next = [...existing, event];
    final trimmed = next.length <= maxEvents ? next : next.sublist(next.length - maxEvents);
    try {
      await _storage.write(
        key: onboardingEventsKey,
        value: jsonEncode([for (final item in trimmed) item.toJson()]),
      );
    } catch (_) {}
    final send = remote;
    if (send == null) return;
    try {
      await send(event);
    } catch (_) {}
  }

  @override
  Future<List<OnboardingEvent>> readLocal() async {
    try {
      final raw = await _storage.read(key: onboardingEventsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => OnboardingEvent.fromJson(item.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

class MemoryOnboardingAnalytics implements OnboardingAnalytics {
  final events = <OnboardingEvent>[];

  @override
  Future<void> track(OnboardingEvent event) async {
    events.add(event);
  }

  @override
  Future<List<OnboardingEvent>> readLocal() async => List.unmodifiable(events);
}

Future<String> readInstallId(FlutterSecureStorage storage) async {
  try {
    final existing = await storage.read(key: installIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = 'install-${DateTime.now().microsecondsSinceEpoch}';
    await storage.write(key: installIdKey, value: created);
    return created;
  } catch (_) {
    return 'install-unknown';
  }
}

class OnboardingRecord {
  const OnboardingRecord({
    required this.status,
    required this.answers,
    required this.purpose,
    required this.awaitingSave,
    required this.questionIndex,
  });

  final OnboardingStatus status;
  final OnboardingAnswers answers;
  final AuthPurpose purpose;
  final bool awaitingSave;
  final int questionIndex;

  static const fresh = OnboardingRecord(
    status: OnboardingStatus.notStarted,
    answers: OnboardingAnswers(),
    purpose: AuthPurpose.signIn,
    awaitingSave: false,
    questionIndex: 0,
  );

  OnboardingRecord copyWith({
    OnboardingStatus? status,
    OnboardingAnswers? answers,
    AuthPurpose? purpose,
    bool? awaitingSave,
    int? questionIndex,
  }) {
    return OnboardingRecord(
      status: status ?? this.status,
      answers: answers ?? this.answers,
      purpose: purpose ?? this.purpose,
      awaitingSave: awaitingSave ?? this.awaitingSave,
      questionIndex: questionIndex ?? this.questionIndex,
    );
  }

  Map<String, dynamic> toJson() => {
        'status': status.wire,
        'answers': answers.toJson(),
        'purpose': purpose.wire,
        'awaitingSave': awaitingSave,
        'questionIndex': questionIndex,
      };

  factory OnboardingRecord.fromJson(Map<String, dynamic> json) {
    final answers = json['answers'];
    final index = (json['questionIndex'] as num?)?.toInt() ?? 0;
    return OnboardingRecord(
      status: OnboardingStatusWire.parse(json['status'] as String?),
      answers: answers is Map
          ? OnboardingAnswers.fromJson(answers.cast<String, dynamic>())
          : const OnboardingAnswers(),
      purpose: AuthPurposeWire.parse(json['purpose'] as String?),
      awaitingSave: json['awaitingSave'] as bool? ?? false,
      questionIndex: index.clamp(0, OnboardingQuestion.values.length - 1),
    );
  }
}

final onboardingAnalyticsProvider = Provider<OnboardingAnalytics>((ref) {
  return LocalOnboardingAnalytics(ref.watch(secureStorageProvider));
});

final onboardingControllerProvider =
    AsyncNotifierProvider<OnboardingController, OnboardingRecord>(OnboardingController.new);

class OnboardingController extends AsyncNotifier<OnboardingRecord> {
  @override
  Future<OnboardingRecord> build() => _read();

  Future<OnboardingRecord> _read() async {
    try {
      final raw = await ref.read(secureStorageProvider).read(key: onboardingStorageKey);
      if (raw == null || raw.isEmpty) return OnboardingRecord.fresh;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return OnboardingRecord.fresh;
      return OnboardingRecord.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return OnboardingRecord.fresh;
    }
  }

  Future<void> _write(OnboardingRecord record) async {
    state = AsyncData(record);
    try {
      await ref.read(secureStorageProvider).write(
            key: onboardingStorageKey,
            value: jsonEncode(record.toJson()),
          );
    } catch (_) {}
  }

  Future<OnboardingRecord> _loaded() async {
    final ready = state.asData?.value;
    if (ready != null) return ready;
    try {
      return await future;
    } catch (_) {
      return OnboardingRecord.fresh;
    }
  }

  Future<void> saveProgress({
    required OnboardingAnswers answers,
    required int questionIndex,
    OnboardingStatus status = OnboardingStatus.inProgress,
  }) async {
    final current = await _loaded();
    return _write(
      current.copyWith(
        answers: answers,
        questionIndex: questionIndex,
        status: current.status == OnboardingStatus.completed
            ? OnboardingStatus.completed
            : status,
      ),
    );
  }

  Future<void> markDraft(OnboardingAnswers answers) async {
    final current = await _loaded();
    return _write(
      current.copyWith(
        answers: answers.copyWith(reachedDraft: true),
        status: OnboardingStatus.inProgress,
        questionIndex: 0,
      ),
    );
  }

  Future<void> setPurpose(AuthPurpose purpose) async {
    final current = await _loaded();
    return _write(current.copyWith(purpose: purpose));
  }

  Future<void> setAwaitingSave(bool value) async {
    final current = await _loaded();
    return _write(current.copyWith(awaitingSave: value));
  }

  Future<void> markCompleted() async {
    final current = await _loaded();
    return _write(
      current.copyWith(
        status: OnboardingStatus.completed,
        awaitingSave: false,
      ),
    );
  }

  Future<void> resetAnswers() async {
    final current = await _loaded();
    return _write(
      current.copyWith(
        status: OnboardingStatus.notStarted,
        answers: OnboardingAnswers(entry: current.answers.entry),
        awaitingSave: false,
        questionIndex: 0,
      ),
    );
  }
}

/// UI helper that fills install id and entry before the analytics sink.
class OnboardingTracker {
  OnboardingTracker(this._ref);

  final Ref _ref;

  Future<void> track(
    String name, {
    required String step,
    Map<String, Object?> props = const {},
  }) async {
    final analytics = _ref.read(onboardingAnalyticsProvider);
    final storage = _ref.read(secureStorageProvider);
    final record = _ref.read(onboardingControllerProvider).asData?.value;
    final installId = await readInstallId(storage);
    await analytics.track(
      OnboardingEvent(
        name: name,
        step: step,
        installId: installId,
        entry: record?.answers.entry.wire ?? 'organic',
        at: DateTime.now().toUtc(),
        props: props,
      ),
    );
  }
}

final onboardingTrackerProvider = Provider<OnboardingTracker>(OnboardingTracker.new);
