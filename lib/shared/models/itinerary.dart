class CommuteLeg {
  const CommuteLeg({
    required this.mode,
    this.notes = '',
    this.minutes,
    this.costThb,
  });

  final String mode;
  final String notes;
  final int? minutes;
  final int? costThb;

  factory CommuteLeg.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const CommuteLeg(mode: 'walk');
    }
    return CommuteLeg(
      mode: json['mode'] as String? ?? 'walk',
      notes: json['notes'] as String? ?? '',
      minutes: (json['minutes'] as num?)?.toInt(),
      costThb: (json['costThb'] as num?)?.toInt(),
    );
  }

  String get label {
    switch (mode) {
      case 'cycle':
        return 'Cycle';
      case 'cab':
        return 'Cab';
      case 'public':
        return 'Transit';
      case 'self_drive':
        return 'Drive';
      case 'flight':
        return 'Flight';
      default:
        return 'Walk';
    }
  }
}

sealed class PlanBlock {
  const PlanBlock();

  factory PlanBlock.fromJson(Map<String, dynamic> json) {
    final kind = json['kind'] as String? ?? 'note';
    if (kind == 'spot' || kind == 'stop') {
      final commuteJson = json['commute'];
      return SpotBlock(
        spotId: json['spotId'] as String? ?? '',
        body: json['body'] as String? ?? '',
        commute: commuteJson is Map
            ? CommuteLeg.fromJson(commuteJson.cast<String, dynamic>())
            : null,
      );
    }
    return NoteBlock(body: json['body'] as String? ?? '');
  }
}

class NoteBlock extends PlanBlock {
  const NoteBlock({required this.body});
  final String body;
}

class SpotBlock extends PlanBlock {
  const SpotBlock({
    required this.spotId,
    required this.body,
    this.commute,
  });

  final String spotId;
  final String body;
  final CommuteLeg? commute;
}

class PlanDay {
  const PlanDay({
    required this.title,
    required this.blocks,
    this.brief = '',
  });

  final String title;
  final String brief;
  final List<PlanBlock> blocks;

  factory PlanDay.fromJson(Map<String, dynamic> json) {
    return PlanDay(
      title: json['title'] as String? ?? '',
      brief: json['brief'] as String? ?? '',
      blocks: (json['blocks'] as List?)
              ?.whereType<Map>()
              .map((e) => PlanBlock.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
    );
  }

  int get stopCount => blocks.whereType<SpotBlock>().length;
}

class Reservation {
  const Reservation({
    required this.id,
    required this.type,
    required this.title,
    required this.fromDay,
    required this.toDay,
    this.estCostThb,
    this.notes = '',
  });

  final String id;
  final String type;
  final String title;
  final int fromDay;
  final int toDay;
  final int? estCostThb;
  final String notes;

  factory Reservation.fromJson(Map<String, dynamic> json) {
    return Reservation(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'experience',
      title: json['title'] as String? ?? '',
      fromDay: (json['fromDay'] as num?)?.toInt() ?? 0,
      toDay: (json['toDay'] as num?)?.toInt() ?? 0,
      estCostThb: (json['estCostThb'] as num?)?.toInt(),
      notes: json['notes'] as String? ?? '',
    );
  }

  bool coversDay(int dayIndex) => dayIndex >= fromDay && dayIndex <= toDay;

  String get typeLabel => switch (type) {
        'stay' || 'hotel' => 'Stay',
        'rental' || 'car' => 'Rental',
        'flight' => 'Flight',
        _ => 'Experience',
      };
}

class ItineraryDetail {
  const ItineraryDetail({
    required this.slug,
    required this.title,
    required this.summary,
    required this.coverUrl,
    required this.days,
    this.reservations = const [],
    this.locked = false,
    this.purchaseOnly = false,
    this.priceInr,
  });

  final String slug;
  final String title;
  final String summary;
  final String coverUrl;
  final List<PlanDay> days;
  final List<Reservation> reservations;
  final bool locked;
  final bool purchaseOnly;
  final int? priceInr;

  factory ItineraryDetail.fromJson(Map<String, dynamic> json) {
    return ItineraryDetail(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      days: (json['days'] as List?)
              ?.whereType<Map>()
              .map((e) => PlanDay.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      reservations: (json['reservations'] as List?)
              ?.whereType<Map>()
              .map((e) => Reservation.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      locked: json['locked'] as bool? ?? false,
      purchaseOnly: json['purchaseOnly'] as bool? ?? false,
      priceInr: (json['priceInr'] as num?)?.toInt(),
    );
  }

  int get totalStops => days.fold(0, (n, d) => n + d.stopCount);

  List<Reservation> reservationsForDay(int dayIndex) =>
      reservations.where((r) => r.coversDay(dayIndex)).toList();
}
