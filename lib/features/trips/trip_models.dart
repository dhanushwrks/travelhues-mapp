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
  });

  final String slug;
  final String title;
  final TripRole myRole;
  final int maxMembers;
  final List<TripMember> members;
  final bool canInvite;

  bool get canEdit => myRole.canEdit;
  bool get isOwner => myRole == TripRole.owner;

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
      );
}

// ── Reservations ──────────────────────────────────────────────────────────

enum ReservationKind { flight, stay, event, other }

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
