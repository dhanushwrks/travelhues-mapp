import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prototype_catalog.dart';
import 'prototype_models.dart';

final prototypeCatalogProvider = Provider<PrototypeCatalog>((ref) => const MockPrototypeCatalog());

class PrototypeState {
  const PrototypeState({
    required this.days,
    required this.undo,
    required this.freeReelsLeft,
    required this.plus,
    required this.unlocked,
    required this.savedReels,
    required this.passport,
    required this.homeAirport,
    required this.budgetInr,
    required this.highlights,
    this.notice = '',
  });

  final List<MockDay> days;
  final List<List<MockDay>> undo;
  final int freeReelsLeft;
  final bool plus;
  final Set<String> unlocked;
  final List<MockReel> savedReels;
  final String passport;
  final String homeAirport;
  final int budgetInr;
  final Set<String> highlights;
  final String notice;

  bool get canShareReel => plus || freeReelsLeft > 0;

  PrototypeState copyWith({
    List<MockDay>? days,
    List<List<MockDay>>? undo,
    int? freeReelsLeft,
    bool? plus,
    Set<String>? unlocked,
    List<MockReel>? savedReels,
    String? passport,
    String? homeAirport,
    int? budgetInr,
    Set<String>? highlights,
    String? notice,
  }) {
    return PrototypeState(
      days: days ?? this.days,
      undo: undo ?? this.undo,
      freeReelsLeft: freeReelsLeft ?? this.freeReelsLeft,
      plus: plus ?? this.plus,
      unlocked: unlocked ?? this.unlocked,
      savedReels: savedReels ?? this.savedReels,
      passport: passport ?? this.passport,
      homeAirport: homeAirport ?? this.homeAirport,
      budgetInr: budgetInr ?? this.budgetInr,
      highlights: highlights ?? this.highlights,
      notice: notice ?? this.notice,
    );
  }
}

class PrototypeController extends Notifier<PrototypeState> {
  @override
  PrototypeState build() {
    final catalog = ref.watch(prototypeCatalogProvider);
    return PrototypeState(
      days: [for (final day in catalog.japanTrip()) day],
      undo: const [],
      freeReelsLeft: 3,
      plus: false,
      unlocked: const {},
      savedReels: const [],
      passport: 'India',
      homeAirport: 'BLR',
      budgetInr: 300000,
      highlights: const {},
    );
  }

  void setPassport(String value) => state = state.copyWith(passport: value);

  void unlock(String itineraryId) {
    state = state.copyWith(unlocked: {...state.unlocked, itineraryId}, notice: 'Itinerary unlocked');
  }

  void upgrade() => state = state.copyWith(plus: true, notice: 'TravelHues Plus is on (demo)');

  /// Returns false when the free reel allowance is used up.
  bool shareReel() {
    if (!state.canShareReel) return false;
    final catalog = ref.read(prototypeCatalogProvider);
    final samples = catalog.sampleReels();
    final next = samples[state.savedReels.length % samples.length];
    state = state.copyWith(
      savedReels: [next, ...state.savedReels],
      freeReelsLeft: state.plus ? state.freeReelsLeft : state.freeReelsLeft - 1,
      notice: '${next.places} places noted from ${next.handle}',
    );
    return true;
  }

  void apply(AssistantProposal proposal) {
    final next = proposal.apply(state.days);
    state = state.copyWith(
      undo: [...state.undo, state.days],
      days: next,
      highlights: {proposal.id},
      notice: proposal.title,
    );
  }

  void undo() {
    if (state.undo.isEmpty) return;
    final previous = state.undo.last;
    state = state.copyWith(
      days: previous,
      undo: state.undo.sublist(0, state.undo.length - 1),
      highlights: const {},
      notice: 'Undone',
    );
  }
}

final prototypeControllerProvider = NotifierProvider<PrototypeController, PrototypeState>(PrototypeController.new);

String visaLine(String passport) => switch (passport) {
      'UAE' => 'UAE passport → Japan: visa waiver with registration',
      'UK' => 'UK passport → Japan: no visa for short stays',
      'USA' => 'US passport → Japan: no visa for short stays',
      'Singapore' => 'Singapore passport → Japan: no visa for short stays',
      _ => 'Indian passport → Japan: visa needed',
    };

bool visaNeeded(String passport) => passport == 'India';
