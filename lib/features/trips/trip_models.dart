enum TripRole { owner, editor, viewer }

TripRole tripRoleFrom(String? value) => switch (value) {
      'owner' => TripRole.owner,
      'editor' => TripRole.editor,
      _ => TripRole.viewer,
    };

extension TripRoleCopy on TripRole {
  String get label => switch (this) {
        TripRole.owner => 'Owner',
        TripRole.editor => 'Editor',
        TripRole.viewer => 'Viewer',
      };

  String get blurb => switch (this) {
        TripRole.owner => 'Runs the trip',
        TripRole.editor => 'Can edit the trip, plans, and reservations',
        TripRole.viewer => 'Can view everything and add expenses',
      };

  bool get canEdit => this != TripRole.viewer;
}

class TripMember {
  const TripMember({
    required this.userId,
    required this.role,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
  });

  final String userId;
  final TripRole role;
  final String username;
  final String displayName;
  final String avatarUrl;

  String get initial => displayName.trim().isEmpty ? '?' : displayName.trim()[0].toUpperCase();

  factory TripMember.fromJson(Map<String, dynamic> json) => TripMember(
        userId: json['userId'] as String? ?? '',
        role: tripRoleFrom(json['role'] as String?),
        username: json['username'] as String? ?? '',
        displayName: json['displayName'] as String? ?? 'Traveller',
        avatarUrl: json['avatarUrl'] as String? ?? '',
      );
}

class TripInfo {
  const TripInfo({
    required this.slug,
    required this.title,
    required this.myRole,
    required this.maxMembers,
    required this.members,
    required this.canInvite,
    this.details,
    this.pendingInvites = const [],
  });

  final String slug;
  final String title;
  final TripRole myRole;
  final int maxMembers;
  final List<TripMember> members;
  final bool canInvite;
  final TripDetails? details;
  final List<PendingInvite> pendingInvites;

  bool get canEdit => myRole.canEdit;
  bool get isOwner => myRole == TripRole.owner;
  bool get setupOpen => details != null && details!.setupStep != 'done';

  TripMember? member(String userId) => members.where((m) => m.userId == userId).firstOrNull;

  /// First name for a traveller, or a neutral word if they have left.
  String nameOf(String userId) {
    final m = member(userId);
    if (m == null) return 'Someone';
    return m.displayName.trim().split(RegExp(r'\s+')).first;
  }

  factory TripInfo.fromJson(Map<String, dynamic> json) => TripInfo(
        slug: json['slug'] as String? ?? '',
        title: json['title'] as String? ?? '',
        myRole: tripRoleFrom(json['myRole'] as String?),
        maxMembers: (json['maxMembers'] as num?)?.toInt() ?? 3,
        members: (json['members'] as List?)
                ?.whereType<Map>()
                .map((e) => TripMember.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
        canInvite: json['canInvite'] as bool? ?? false,
        details: json['details'] is Map
            ? TripDetails.fromJson((json['details'] as Map).cast<String, dynamic>())
            : null,
        pendingInvites: (json['pendingInvites'] as List?)
                ?.whereType<Map>()
                .map((e) => PendingInvite.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

class TripSource {
  const TripSource({
    required this.storySlug,
    required this.itinerarySlug,
    required this.title,
    required this.creatorName,
  });

  final String storySlug;
  final String itinerarySlug;
  final String title;
  final String creatorName;

  factory TripSource.fromJson(Map<String, dynamic> json) => TripSource(
        storySlug: json['storySlug'] as String? ?? '',
        itinerarySlug: json['itinerarySlug'] as String? ?? '',
        title: json['title'] as String? ?? '',
        creatorName: json['creatorName'] as String? ?? '',
      );
}

class TripDetails {
  const TripDetails({
    required this.startDate,
    required this.endDate,
    required this.days,
    required this.nights,
    required this.origin,
    required this.setupStep,
    required this.source,
  });

  final String startDate;
  final String endDate;
  final int days;
  final int nights;
  final String origin;
  final String setupStep;
  final TripSource? source;

  factory TripDetails.fromJson(Map<String, dynamic> json) => TripDetails(
        startDate: json['startDate'] as String? ?? '',
        endDate: json['endDate'] as String? ?? '',
        days: (json['days'] as num?)?.toInt() ?? 1,
        nights: (json['nights'] as num?)?.toInt() ?? 0,
        origin: json['origin'] as String? ?? '',
        setupStep: json['setupStep'] as String? ?? 'done',
        source: json['sourceItinerary'] is Map
            ? TripSource.fromJson((json['sourceItinerary'] as Map).cast<String, dynamic>())
            : null,
      );
}

class PendingInvite {
  const PendingInvite({required this.id, required this.role, required this.expiresAt, required this.url});

  final String id;
  final TripRole role;
  final String expiresAt;
  final String url;

  factory PendingInvite.fromJson(Map<String, dynamic> json) => PendingInvite(
        id: json['id'] as String? ?? '',
        role: tripRoleFrom(json['role'] as String?),
        expiresAt: json['expiresAt'] as String? ?? '',
        url: json['url'] as String? ?? '',
      );
}

// ── Reservations ──────────────────────────────────────────────────────────

enum ReservationKind { flight, stay, event, other, bus, train, drive }

enum ReservationStatus { booked, toBook, skipped }

ReservationStatus reservationStatusFrom(String? value) => switch (value) {
      'to_book' => ReservationStatus.toBook,
      'skipped' => ReservationStatus.skipped,
      _ => ReservationStatus.booked,
    };

extension ReservationStatusWire on ReservationStatus {
  String get wire => switch (this) {
        ReservationStatus.booked => 'booked',
        ReservationStatus.toBook => 'to_book',
        ReservationStatus.skipped => 'skipped',
      };

  String get label => switch (this) {
        ReservationStatus.booked => 'Booked',
        ReservationStatus.toBook => 'To book',
        ReservationStatus.skipped => 'Skipped',
      };
}

ReservationKind reservationKindFrom(String? value) => ReservationKind.values.firstWhere(
      (k) => k.name == value,
      orElse: () => ReservationKind.other,
    );

class TripAttachment {
  const TripAttachment({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
  });

  final String id;
  final String fileName;
  final String mimeType;
  final int sizeBytes;

  bool get isPdf => mimeType == 'application/pdf';

  factory TripAttachment.fromJson(Map<String, dynamic> json) => TripAttachment(
        id: json['id'] as String? ?? '',
        fileName: json['fileName'] as String? ?? 'File',
        mimeType: json['mimeType'] as String? ?? '',
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      );
}

class Reservation {
  const Reservation({
    required this.id,
    required this.kind,
    required this.title,
    required this.provider,
    required this.confirmationCode,
    required this.startAt,
    required this.endAt,
    required this.fromPlace,
    required this.toPlace,
    required this.location,
    required this.costInr,
    required this.notes,
    required this.attachments,
    this.direction = '',
    this.status = ReservationStatus.booked,
    this.source = 'manual',
    this.details = const {},
  });

  final String id;
  final ReservationKind kind;
  final String title;
  final String provider;
  final String confirmationCode;
  final String startAt;
  final String endAt;
  final String fromPlace;
  final String toPlace;
  final String location;
  final double? costInr;
  final String notes;
  final List<TripAttachment> attachments;
  final String direction;
  final ReservationStatus status;
  final String source;
  final Map<String, dynamic> details;

  bool get simulated => source == 'simulated_lookup' || details['sample'] == true;
  bool get routed =>
      kind == ReservationKind.flight ||
      kind == ReservationKind.bus ||
      kind == ReservationKind.train ||
      kind == ReservationKind.drive;

  factory Reservation.fromJson(Map<String, dynamic> json) => Reservation(
        id: json['id'] as String? ?? '',
        kind: reservationKindFrom(json['kind'] as String?),
        title: json['title'] as String? ?? '',
        provider: json['provider'] as String? ?? '',
        confirmationCode: json['confirmationCode'] as String? ?? '',
        startAt: json['startAt'] as String? ?? '',
        endAt: json['endAt'] as String? ?? '',
        fromPlace: json['fromPlace'] as String? ?? '',
        toPlace: json['toPlace'] as String? ?? '',
        location: json['location'] as String? ?? '',
        costInr: (json['costInr'] as num?)?.toDouble(),
        notes: json['notes'] as String? ?? '',
        direction: json['direction'] as String? ?? '',
        status: reservationStatusFrom(json['status'] as String?),
        source: json['source'] as String? ?? 'manual',
        details: (json['details'] as Map?)?.cast<String, dynamic>() ?? const {},
        attachments: (json['attachments'] as List?)
                ?.whereType<Map>()
                .map((e) => TripAttachment.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

// ── Expenses ──────────────────────────────────────────────────────────────

enum SplitMode { equal, quantity, percent, amount }

SplitMode splitModeFrom(String? value) =>
    SplitMode.values.firstWhere((m) => m.name == value, orElse: () => SplitMode.equal);

const expenseCategories = ['food', 'stay', 'transport', 'activities', 'shopping', 'other'];

class ExpenseShare {
  const ExpenseShare({required this.userId, required this.value, required this.amountInr});

  final String userId;
  final double value;
  final double amountInr;

  factory ExpenseShare.fromJson(Map<String, dynamic> json) => ExpenseShare(
        userId: json['userId'] as String? ?? '',
        value: (json['value'] as num?)?.toDouble() ?? 0,
        amountInr: (json['amountInr'] as num?)?.toDouble() ?? 0,
      );
}

class Expense {
  const Expense({
    required this.id,
    required this.title,
    required this.amountInr,
    required this.paidBy,
    required this.splitMode,
    required this.shares,
    required this.category,
    required this.spentOn,
    required this.notes,
    required this.canEdit,
  });

  final String id;
  final String title;
  final double amountInr;
  final String paidBy;
  final SplitMode splitMode;
  final List<ExpenseShare> shares;
  final String category;
  final String spentOn;
  final String notes;
  final bool canEdit;

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        amountInr: (json['amountInr'] as num?)?.toDouble() ?? 0,
        paidBy: json['paidBy'] as String? ?? '',
        splitMode: splitModeFrom(json['splitMode'] as String?),
        shares: (json['shares'] as List?)
                ?.whereType<Map>()
                .map((e) => ExpenseShare.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
        category: json['category'] as String? ?? 'other',
        spentOn: json['spentOn'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
        canEdit: json['canEdit'] as bool? ?? false,
      );
}

class Balance {
  const Balance({
    required this.userId,
    required this.paidInr,
    required this.owedInr,
    required this.netInr,
  });

  final String userId;
  final double paidInr;
  final double owedInr;
  final double netInr;

  factory Balance.fromJson(Map<String, dynamic> json) => Balance(
        userId: json['userId'] as String? ?? '',
        paidInr: (json['paidInr'] as num?)?.toDouble() ?? 0,
        owedInr: (json['owedInr'] as num?)?.toDouble() ?? 0,
        netInr: (json['netInr'] as num?)?.toDouble() ?? 0,
      );
}

class Transfer {
  const Transfer({required this.fromUserId, required this.toUserId, required this.amountInr});

  final String fromUserId;
  final String toUserId;
  final double amountInr;

  factory Transfer.fromJson(Map<String, dynamic> json) => Transfer(
        fromUserId: json['fromUserId'] as String? ?? '',
        toUserId: json['toUserId'] as String? ?? '',
        amountInr: (json['amountInr'] as num?)?.toDouble() ?? 0,
      );
}

class Settlement {
  const Settlement({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.amountInr,
    required this.note,
    required this.settledOn,
    required this.canRemove,
  });

  final String id;
  final String fromUserId;
  final String toUserId;
  final double amountInr;
  final String note;
  final String settledOn;
  final bool canRemove;

  factory Settlement.fromJson(Map<String, dynamic> json) => Settlement(
        id: json['id'] as String? ?? '',
        fromUserId: json['fromUserId'] as String? ?? '',
        toUserId: json['toUserId'] as String? ?? '',
        amountInr: (json['amountInr'] as num?)?.toDouble() ?? 0,
        note: json['note'] as String? ?? '',
        settledOn: json['settledOn'] as String? ?? '',
        canRemove: json['canRemove'] as bool? ?? false,
      );
}

class Ledger {
  const Ledger({
    required this.totalInr,
    required this.expenses,
    required this.balances,
    required this.transfers,
    required this.settlements,
  });

  final double totalInr;
  final List<Expense> expenses;
  final List<Balance> balances;
  final List<Transfer> transfers;
  final List<Settlement> settlements;

  Balance? balanceOf(String userId) => balances.where((b) => b.userId == userId).firstOrNull;

  factory Ledger.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) make) =>
        (json[key] as List?)?.whereType<Map>().map((e) => make(e.cast<String, dynamic>())).toList() ?? <T>[];
    return Ledger(
      totalInr: (json['totalInr'] as num?)?.toDouble() ?? 0,
      expenses: list('expenses', Expense.fromJson),
      balances: list('balances', Balance.fromJson),
      transfers: list('transfers', Transfer.fromJson),
      settlements: list('settlements', Settlement.fromJson),
    );
  }
}
