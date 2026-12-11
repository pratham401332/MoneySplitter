import 'package:cloud_firestore/cloud_firestore.dart';

/// Converts a rupee amount to integer paise, rounding to the nearest paisa.
int rupeesToPaise(double rupees) => (rupees * 100).round();

/// Converts integer paise to a rupee double for display or legacy callers.
double paiseToRupees(int paise) => paise / 100.0;

/// Formats integer paise in INR currency (e.g. `₹125.50` or `-₹125.50`).
String formatPaise(int paise) {
  final sign = paise < 0 ? '-' : '';
  final absPaise = paise.abs();
  final rupees = absPaise ~/ 100;
  final remainder = absPaise % 100;
  return '$sign₹$rupees.${remainder.toString().padLeft(2, '0')}';
}

/// Splits [totalPaise] equally across [memberIds], distributing any remainder
/// paise deterministically (1 paisa each to the first `totalPaise % n` members)
/// so the sum of shares always equals [totalPaise] exactly.
Map<String, int> splitPaiseEqually(int totalPaise, List<String> memberIds) {
  if (memberIds.isEmpty) return const {};
  if (totalPaise < 0) {
    throw ArgumentError.value(totalPaise, 'totalPaise', 'Cannot split a negative amount');
  }

  final count = memberIds.length;
  final baseShare = totalPaise ~/ count;
  final remainder = totalPaise % count;

  final Map<String, int> shares = {};
  for (int i = 0; i < count; i++) {
    shares[memberIds[i]] = baseShare + (i < remainder ? 1 : 0);
  }
  return shares;
}

DateTime _parseDateTime(dynamic value, {DateTime? fallback}) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is String) {
    return DateTime.tryParse(value) ?? (fallback ?? DateTime.now());
  }
  return fallback ?? DateTime.now();
}

DateTime? _parseNullableDateTime(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is String) return DateTime.tryParse(value);
  return null;
}

int _parsePaise(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return 0;
}

/// Authenticated user profile stored in `users/{uid}`.
class UserProfile {
  final String uid;
  final String name;
  final String email;
  final String? upiId;
  final DateTime updatedAt;

  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    this.upiId,
    required this.updatedAt,
  });

  UserProfile copyWith({
    String? name,
    String? email,
    String? upiId,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      uid: uid,
      name: name ?? this.name,
      email: email ?? this.email,
      upiId: upiId ?? this.upiId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Member toMember({DateTime? joinedAt}) {
    return Member(
      id: uid,
      name: name,
      upiId: upiId,
      email: email,
      joinedAt: joinedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'name': name,
      'email': email,
      'upiId': (upiId != null && upiId!.trim().isNotEmpty) ? upiId!.trim() : null,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory UserProfile.fromMap(Map<String, dynamic> map, {String? uid}) {
    return UserProfile(
      uid: uid ?? (map['uid'] as String? ?? ''),
      name: map['name'] as String? ?? 'User',
      email: map['email'] as String? ?? '',
      upiId: map['upiId'] as String?,
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }
}

class Member {
  final String id;
  final String name;
  final String? upiId;
  final String? email;
  final DateTime? joinedAt;

  Member({
    required this.id,
    required this.name,
    this.upiId,
    this.email,
    this.joinedAt,
  });

  Member copyWith({
    String? id,
    String? name,
    String? upiId,
    String? email,
    DateTime? joinedAt,
  }) {
    return Member(
      id: id ?? this.id,
      name: name ?? this.name,
      upiId: upiId ?? this.upiId,
      email: email ?? this.email,
      joinedAt: joinedAt ?? this.joinedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'upiId': (upiId != null && upiId!.trim().isNotEmpty) ? upiId!.trim() : null,
      'email': email,
      if (joinedAt != null) 'joinedAt': Timestamp.fromDate(joinedAt!),
    };
  }

  factory Member.fromMap(Map<String, dynamic> map, {String? id}) {
    return Member(
      id: id ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? 'Unknown',
      upiId: map['upiId'] as String?,
      email: map['email'] as String?,
      joinedAt: _parseNullableDateTime(map['joinedAt']),
    );
  }
}

class Expense {
  final String id;
  final String description;
  final int totalAmountPaise;
  final String payerId;
  final Map<String, int> sharesPaise; // memberId -> amount owed in paise
  final String category;
  final DateTime date;
  final String? createdBy;
  final DateTime? updatedAt;

  /// Rupee convenience getter for UI display and legacy callers.
  double get totalAmount => paiseToRupees(totalAmountPaise);

  /// Rupee convenience getter for UI display and legacy callers.
  Map<String, double> get shares =>
      sharesPaise.map((key, value) => MapEntry(key, paiseToRupees(value)));

  Expense({
    required this.id,
    required this.description,
    int? totalAmountPaise,
    double? totalAmount,
    required this.payerId,
    Map<String, int>? sharesPaise,
    Map<String, double>? shares,
    required this.category,
    required this.date,
    this.createdBy,
    this.updatedAt,
  })  : assert(
          totalAmountPaise != null || totalAmount != null,
          'Either totalAmountPaise or totalAmount must be provided',
        ),
        assert(
          sharesPaise != null || shares != null,
          'Either sharesPaise or shares must be provided',
        ),
        totalAmountPaise = totalAmountPaise ?? rupeesToPaise(totalAmount!),
        sharesPaise = Map.unmodifiable(
          sharesPaise ??
              shares!.map((key, value) => MapEntry(key, rupeesToPaise(value))),
        );

  Expense copyWith({
    String? id,
    String? description,
    int? totalAmountPaise,
    String? payerId,
    Map<String, int>? sharesPaise,
    String? category,
    DateTime? date,
    String? createdBy,
    DateTime? updatedAt,
  }) {
    return Expense(
      id: id ?? this.id,
      description: description ?? this.description,
      totalAmountPaise: totalAmountPaise ?? this.totalAmountPaise,
      payerId: payerId ?? this.payerId,
      sharesPaise: sharesPaise ?? this.sharesPaise,
      category: category ?? this.category,
      date: date ?? this.date,
      createdBy: createdBy ?? this.createdBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'description': description,
      'totalAmountPaise': totalAmountPaise,
      'payerId': payerId,
      'sharesPaise': sharesPaise,
      'category': category,
      'date': Timestamp.fromDate(date),
      if (createdBy != null) 'createdBy': createdBy,
      'updatedAt': Timestamp.fromDate(updatedAt ?? DateTime.now()),
    };
  }

  factory Expense.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawShares =
        map['sharesPaise'] as Map<String, dynamic>? ??
        map['shares'] as Map<String, dynamic>? ??
        const {};

    final parsedShares = <String, int>{};
    if (map.containsKey('sharesPaise')) {
      for (final entry in rawShares.entries) {
        parsedShares[entry.key] = _parsePaise(entry.value);
      }
    } else {
      for (final entry in rawShares.entries) {
        final v = entry.value;
        parsedShares[entry.key] = v is num ? rupeesToPaise(v.toDouble()) : 0;
      }
    }

    final int amountPaise;
    if (map.containsKey('totalAmountPaise')) {
      amountPaise = _parsePaise(map['totalAmountPaise']);
    } else {
      final legacyTotal = map['totalAmount'];
      amountPaise = legacyTotal is num ? rupeesToPaise(legacyTotal.toDouble()) : 0;
    }

    return Expense(
      id: id ?? (map['id'] as String? ?? ''),
      description: map['description'] as String? ?? '',
      totalAmountPaise: amountPaise,
      payerId: map['payerId'] as String? ?? '',
      sharesPaise: parsedShares,
      category: map['category'] as String? ?? 'Other',
      date: _parseDateTime(map['date']),
      createdBy: map['createdBy'] as String?,
      updatedAt: _parseNullableDateTime(map['updatedAt']),
    );
  }
}

/// Represents a single optimal settlement transaction computed by [SettlementEngine].
class SettlementTransaction {
  final String debtorId;
  final String creditorId;
  final int amountPaise;

  double get amount => paiseToRupees(amountPaise);

  const SettlementTransaction({
    required this.debtorId,
    required this.creditorId,
    required this.amountPaise,
  });
}

/// Represents a persisted settlement payment stored in `groups/{groupId}/settlements/{id}`.
class RecordedSettlement {
  final String id;
  final String debtorId;
  final String creditorId;
  final int amountPaise;
  final String? note;
  final String recordedBy;
  final DateTime settledAt;

  double get amount => paiseToRupees(amountPaise);

  const RecordedSettlement({
    required this.id,
    required this.debtorId,
    required this.creditorId,
    required this.amountPaise,
    this.note,
    required this.recordedBy,
    required this.settledAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'debtorId': debtorId,
      'creditorId': creditorId,
      'amountPaise': amountPaise,
      if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      'recordedBy': recordedBy,
      'settledAt': Timestamp.fromDate(settledAt),
    };
  }

  factory RecordedSettlement.fromMap(Map<String, dynamic> map, {String? id}) {
    final int paise;
    if (map.containsKey('amountPaise')) {
      paise = _parsePaise(map['amountPaise']);
    } else {
      final legacy = map['amount'];
      paise = legacy is num ? rupeesToPaise(legacy.toDouble()) : 0;
    }

    return RecordedSettlement(
      id: id ?? (map['id'] as String? ?? ''),
      debtorId: map['debtorId'] as String? ?? '',
      creditorId: map['creditorId'] as String? ?? '',
      amountPaise: paise,
      note: map['note'] as String?,
      recordedBy: map['recordedBy'] as String? ?? '',
      settledAt: _parseDateTime(map['settledAt']),
    );
  }
}

/// Represents a secure group invitation stored in `invites/{token}`.
class GroupInvite {
  final String token;
  final String groupId;
  final String groupName;
  final String createdBy;
  final String? invitedEmail;
  final List<String> usedBy;
  final int? maxUses;
  final DateTime expiresAt;
  final bool revoked;
  final DateTime createdAt;

  const GroupInvite({
    required this.token,
    required this.groupId,
    required this.groupName,
    required this.createdBy,
    this.invitedEmail,
    this.usedBy = const [],
    this.maxUses,
    required this.expiresAt,
    this.revoked = false,
    required this.createdAt,
  });

  bool isValidFor({
    required String uid,
    String? email,
    DateTime? now,
  }) {
    final checkTime = now ?? DateTime.now();
    if (revoked) return false;
    if (!expiresAt.isAfter(checkTime)) return false;
    if (usedBy.contains(uid)) return false;
    if (maxUses != null && usedBy.length >= maxUses!) return false;
    if (invitedEmail != null && invitedEmail!.trim().isNotEmpty) {
      if (email == null ||
          email.trim().toLowerCase() != invitedEmail!.trim().toLowerCase()) {
        return false;
      }
    }
    return true;
  }

  Map<String, dynamic> toMap() {
    return {
      'token': token,
      'groupId': groupId,
      'groupName': groupName,
      'createdBy': createdBy,
      'invitedEmail': (invitedEmail != null && invitedEmail!.trim().isNotEmpty)
          ? invitedEmail!.trim().toLowerCase()
          : null,
      'usedBy': usedBy,
      'maxUses': maxUses,
      'expiresAt': Timestamp.fromDate(expiresAt),
      'revoked': revoked,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory GroupInvite.fromMap(Map<String, dynamic> map, {String? token}) {
    final rawUsedBy = map['usedBy'] as List<dynamic>? ?? const [];
    return GroupInvite(
      token: token ?? (map['token'] as String? ?? ''),
      groupId: map['groupId'] as String? ?? '',
      groupName: map['groupName'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      invitedEmail: map['invitedEmail'] as String?,
      usedBy: rawUsedBy.whereType<String>().toList(),
      maxUses: map['maxUses'] as int?,
      expiresAt: _parseDateTime(map['expiresAt']),
      revoked: map['revoked'] as bool? ?? false,
      createdAt: _parseDateTime(map['createdAt']),
    );
  }
}

/// Represents a shared expense group stored in `groups/{groupId}`.
class GroupModel {
  final String id;
  final String name;
  final String createdBy;
  final String? activeInviteToken;
  final List<String> memberIds;
  final List<Member> members;
  final DateTime createdAt;
  final DateTime updatedAt;

  const GroupModel({
    required this.id,
    required this.name,
    required this.createdBy,
    this.activeInviteToken,
    required this.memberIds,
    required this.members,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'createdBy': createdBy,
      'activeInviteToken': activeInviteToken,
      'memberIds': memberIds,
      'members': {for (final m in members) m.id: m.toMap()},
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  factory GroupModel.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawMembers = map['members'] as Map<String, dynamic>? ?? const {};
    final parsedMembers = rawMembers.entries
        .where((e) => e.value is Map<String, dynamic>)
        .map((e) => Member.fromMap(e.value as Map<String, dynamic>, id: e.key))
        .toList();

    final rawMemberIds = map['memberIds'] as List<dynamic>? ?? const [];
    final parsedMemberIds = rawMemberIds.whereType<String>().toList();

    return GroupModel(
      id: id ?? (map['id'] as String? ?? ''),
      name: map['name'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      activeInviteToken: map['activeInviteToken'] as String?,
      memberIds: parsedMemberIds,
      members: parsedMembers,
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }
}
