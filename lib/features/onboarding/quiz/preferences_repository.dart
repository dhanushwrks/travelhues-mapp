import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/api_client.dart';
import '../../../core/env.dart';
import '../../../shared/people_repository.dart';
import 'budget_presets.dart';
import 'onboarding_models.dart';

/// Writes durable taste after sign-in.
///
/// Hobbies and home airport go through the profile API, which already has
/// those columns. [writeRemotePreferences] is the proposed traveler_preferences
/// table. A missing table or a rejected write leaves the on-device copy as
/// the source of truth.
class OnboardingPreferencesRepository {
  const OnboardingPreferencesRepository({
    required this.updateProfile,
    this.writeRemotePreferences,
    this.lookupUserId,
  });

  final Future<void> Function(Map<String, dynamic> patch) updateProfile;
  final Future<void> Function(Map<String, dynamic> row)? writeRemotePreferences;
  final Future<String?> Function()? lookupUserId;

  Future<PreferencesSyncResult> sync({
    required OnboardingAnswers answers,
    required OnboardingStatus status,
  }) async {
    var profile = false;
    var remote = false;
    final patch = <String, dynamic>{};
    if (answers.interests.isNotEmpty) patch['hobbies'] = answers.interests;
    final airport = answers.homeAirport?.trim() ?? '';
    if (airport.isNotEmpty) patch['homeAirport'] = airport;
    if (patch.isNotEmpty) {
      try {
        await updateProfile(patch);
        profile = true;
      } catch (_) {}
    }

    final write = writeRemotePreferences;
    if (write != null && lookupUserId != null) {
      try {
        final userId = await lookupUserId!.call();
        if (userId != null && userId.isNotEmpty) {
          await write({
            'user_id': userId,
            'pace': answers.pace?.name,
            'default_companions': answers.companions?.wire,
            'onboarding_status': status == OnboardingStatus.completed
                ? 'completed'
                : status == OnboardingStatus.skipped
                    ? 'skipped'
                    : 'not_started',
            'onboarding_entry': answers.entry.wire,
            if (status == OnboardingStatus.completed)
              'onboarding_completed_at': DateTime.now().toUtc().toIso8601String(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
          remote = true;
        }
      } catch (_) {}
    }
    return PreferencesSyncResult(profileSaved: profile, remoteSaved: remote);
  }
}

class PreferencesSyncResult {
  const PreferencesSyncResult({required this.profileSaved, required this.remoteSaved});

  final bool profileSaved;
  final bool remoteSaved;
}

/// Trip-detail fields the API already accepts, plus the proposed budget columns.
class TripDetailPayload {
  const TripDetailPayload({required this.core, required this.extended});

  final Map<String, dynamic> core;
  final Map<String, dynamic> extended;
}

TripDetailPayload tripDetailPayload(OnboardingAnswers answers) {
  final core = <String, dynamic>{
    'days': answers.days,
    'origin': originLabel(answers.homeAirport),
    'setupStep': 'done',
    if (answers.start != null) 'startDate': _iso(answers.start!),
  };
  final extended = <String, dynamic>{
    ...core,
    'datePrecision': answers.datePrecision.name,
    'targetMonth': answers.targetMonth,
    'budgetIncludesTravel': true,
    'budgetCurrency': 'INR',
    'budgetSource': budgetSourceWire(answers.budgetSource),
    if (answers.companions != null) 'companions': answers.companions!.wire,
    if (answers.companions != null || answers.partySize != null) 'partySize': answers.party,
    if (answers.budgetBand != null) 'budgetBand': answers.budgetBand!.name,
    if (answers.budgetTotalInr != null) 'budgetTotalInr': answers.budgetTotalInr,
    if (answers.pace != null) 'pace': answers.pace!.name,
  };
  return TripDetailPayload(core: core, extended: extended);
}

String budgetSourceWire(BudgetSource? source) => switch (source) {
      BudgetSource.preset => 'preset',
      BudgetSource.custom => 'custom',
      BudgetSource.notSure || null => 'not_sure',
    };

/// City name for a home-airport code, used as the trip origin.
String originLabel(String? code) {
  if (code == null || code.isEmpty) return '';
  const airports = [
    ('BLR', 'Bengaluru'),
    ('BOM', 'Mumbai'),
    ('HYD', 'Hyderabad'),
    ('DEL', 'Delhi'),
    ('MAA', 'Chennai'),
  ];
  for (final airport in airports) {
    if (airport.$1 == code) return airport.$2;
  }
  return code;
}

String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

final onboardingPreferencesProvider = Provider<OnboardingPreferencesRepository>((ref) {
  final people = ref.watch(peopleRepositoryProvider);
  return OnboardingPreferencesRepository(
    updateProfile: (patch) async {
      await people.updateMe(patch);
    },
    lookupUserId: () => lookupProfileId(ref),
    writeRemotePreferences: writeTravelerPreferences,
  );
});

Future<String?> lookupProfileId(Ref ref) async {
  try {
    final response = await ref.read(dioProvider).get<Map<String, dynamic>>('/me');
    final data = response.data;
    final id = data?['id'] ?? data?['userId'];
    if (id is String && id.isNotEmpty) return id;
  } catch (_) {}
  return null;
}

/// Upserts traveler_preferences when the Supabase client is up and the table
/// accepts the row. Callers catch every failure, including a missing table.
Future<void> writeTravelerPreferences(Map<String, dynamic> row) async {
  if (!AppEnv.supabaseReady) {
    throw StateError('Supabase is not configured');
  }
  final SupabaseClient client;
  try {
    client = Supabase.instance.client;
  } catch (_) {
    throw StateError('Supabase is not initialised');
  }
  await client.from('traveler_preferences').upsert(row);
}
