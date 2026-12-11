import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/expense_models.dart';

/// Domain exception thrown by [GroupService] operations with user-safe messages.
class GroupServiceException implements Exception {
  final String message;
  const GroupServiceException(this.message);

  @override
  String toString() => message;
}

/// Pure helpers for creating and parsing `moneysplitter://join?token=...` links.
class InviteLinkHelper {
  static const String scheme = 'moneysplitter';
  static const String host = 'join';

  /// Generates a deep link for [token].
  static String buildInviteLink(String token) {
    return Uri(
      scheme: scheme,
      host: host,
      queryParameters: {'token': token},
    ).toString();
  }

  /// Extracts a normalized invite token from either a raw token string or a
  /// pasted/received invite URL (`moneysplitter://join?token=...` or `?code=...`).
  static String? extractToken(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.contains('://') || trimmed.contains('?')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null) {
        final fromQuery =
            uri.queryParameters['token'] ?? uri.queryParameters['code'];
        if (fromQuery != null && fromQuery.trim().isNotEmpty) {
          return fromQuery.trim().toUpperCase();
        }
        if (uri.pathSegments.isNotEmpty) {
          final last = uri.pathSegments.last.trim();
          if (last.isNotEmpty) return last.toUpperCase();
        }
      }
    }

    // Strip whitespace and uppercase raw token input.
    final cleaned = trimmed.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    return cleaned.isEmpty ? null : cleaned;
  }
}

/// Abstract group & invitation repository contract for Riverpod & offline tests.
abstract class GroupService {
  Stream<List<GroupModel>> watchUserGroups(String uid);
  Stream<GroupModel?> watchGroup(String groupId);
  Stream<List<Expense>> watchExpenses(String groupId);

  Future<void> addExpense({required String groupId, required Expense expense});

  Future<void> updateExpense({
    required String groupId,
    required Expense expense,
  });

  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  });

  Future<GroupModel> createGroup({
    required String name,
    required UserProfile creator,
  });

  Future<GroupInvite> createInvite({
    required String groupId,
    required String groupName,
    required String createdByUid,
    String? invitedEmail,
    int? maxUses,
    Duration ttl = const Duration(days: 7),
  });

  Future<GroupInvite?> getInvite(String token);

  Future<void> revokeInvite({required String token, required String groupId});

  Future<GroupModel> joinGroupByToken({
    required String tokenOrLink,
    required UserProfile user,
  });
}

/// Cloud Firestore implementation of [GroupService].
class FirestoreGroupService implements GroupService {
  final FirebaseFirestore _firestore;
  final Random _secureRandom;

  static const _tokenAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  FirestoreGroupService({FirebaseFirestore? firestore, Random? random})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _secureRandom = random ?? Random.secure();

  String _generateSecureToken({int length = 12}) {
    return List.generate(
      length,
      (_) => _tokenAlphabet[_secureRandom.nextInt(_tokenAlphabet.length)],
    ).join();
  }

  Member _safeMemberFromProfile(
    UserProfile user, {
    required DateTime joinedAt,
  }) {
    final trimmedName = user.name.trim();
    final safeName = trimmedName.isEmpty
        ? 'Member'
        : (trimmedName.length > 80
              ? trimmedName.substring(0, 80)
              : trimmedName);
    return user.copyWith(name: safeName).toMember(joinedAt: joinedAt);
  }

  @override
  Stream<List<GroupModel>> watchUserGroups(String uid) {
    return _firestore
        .collection('groups')
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
          final groups =
              snapshot.docs
                  .map((doc) => GroupModel.fromMap(doc.data(), id: doc.id))
                  .toList()
                ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          return groups;
        });
  }

  @override
  Stream<GroupModel?> watchGroup(String groupId) {
    return _firestore.collection('groups').doc(groupId).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return GroupModel.fromMap(data, id: doc.id);
    });
  }

  @override
  Stream<List<Expense>> watchExpenses(String groupId) {
    return _firestore
        .collection('groups')
        .doc(groupId)
        .collection('expenses')
        .snapshots()
        .map((snapshot) {
          final expenses =
              snapshot.docs
                  .map((doc) => Expense.fromMap(doc.data(), id: doc.id))
                  .toList()
                ..sort((a, b) => b.date.compareTo(a.date));
          return expenses;
        });
  }

  @override
  Future<void> addExpense({
    required String groupId,
    required Expense expense,
  }) async {
    try {
      await _firestore
          .collection('groups')
          .doc(groupId)
          .collection('expenses')
          .doc(expense.id)
          .set(expense.toMap());
    } on FirebaseException catch (e) {
      throw GroupServiceException(
        e.message ?? 'Could not save expense. Please try again.',
      );
    }
  }

  @override
  Future<void> updateExpense({
    required String groupId,
    required Expense expense,
  }) async {
    try {
      await _firestore
          .collection('groups')
          .doc(groupId)
          .collection('expenses')
          .doc(expense.id)
          .update(expense.copyWith(updatedAt: DateTime.now()).toMap());
    } on FirebaseException catch (e) {
      throw GroupServiceException(
        e.message ?? 'Could not update expense. Please try again.',
      );
    }
  }

  @override
  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    try {
      await _firestore
          .collection('groups')
          .doc(groupId)
          .collection('expenses')
          .doc(expenseId)
          .delete();
    } on FirebaseException catch (e) {
      throw GroupServiceException(
        e.message ?? 'Could not delete expense. Please try again.',
      );
    }
  }

  @override
  Future<GroupModel> createGroup({
    required String name,
    required UserProfile creator,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const GroupServiceException('Please enter a group name.');
    }
    if (trimmedName.length > 100) {
      throw const GroupServiceException(
        'Group name must be 100 characters or fewer.',
      );
    }

    final docRef = _firestore.collection('groups').doc();
    final now = DateTime.now();
    final member = _safeMemberFromProfile(creator, joinedAt: now);

    final group = GroupModel(
      id: docRef.id,
      name: trimmedName,
      createdBy: creator.uid,
      activeInviteToken: null,
      memberIds: [creator.uid],
      members: [member],
      createdAt: now,
      updatedAt: now,
    );

    await docRef.set(group.toMap());
    return group;
  }

  @override
  Future<GroupInvite> createInvite({
    required String groupId,
    required String groupName,
    required String createdByUid,
    String? invitedEmail,
    int? maxUses,
    Duration ttl = const Duration(days: 7),
  }) async {
    final now = DateTime.now();
    final token = _generateSecureToken();
    final cleanedEmail =
        (invitedEmail != null && invitedEmail.trim().isNotEmpty)
        ? invitedEmail.trim().toLowerCase()
        : null;

    final invite = GroupInvite(
      token: token,
      groupId: groupId,
      groupName: groupName,
      createdBy: createdByUid,
      invitedEmail: cleanedEmail,
      usedBy: const [],
      maxUses: maxUses,
      expiresAt: now.add(ttl),
      revoked: false,
      createdAt: now,
    );

    final batch = _firestore.batch();
    batch.set(_firestore.collection('invites').doc(token), invite.toMap());
    batch.update(_firestore.collection('groups').doc(groupId), {
      'activeInviteToken': token,
      'updatedAt': Timestamp.fromDate(now),
    });
    await batch.commit();

    return invite;
  }

  @override
  Future<GroupInvite?> getInvite(String token) async {
    final normalized = InviteLinkHelper.extractToken(token);
    if (normalized == null) return null;

    final doc = await _firestore.collection('invites').doc(normalized).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return GroupInvite.fromMap(data, token: doc.id);
  }

  @override
  Future<void> revokeInvite({
    required String token,
    required String groupId,
  }) async {
    final normalized = InviteLinkHelper.extractToken(token);
    if (normalized == null) return;

    final now = DateTime.now();
    final inviteRef = _firestore.collection('invites').doc(normalized);
    final groupRef = _firestore.collection('groups').doc(groupId);

    await _firestore.runTransaction((tx) async {
      final groupSnap = await tx.get(groupRef);
      tx.update(inviteRef, {'revoked': true});
      if (groupSnap.exists &&
          groupSnap.data()?['activeInviteToken'] == normalized) {
        tx.update(groupRef, {
          'activeInviteToken': null,
          'updatedAt': Timestamp.fromDate(now),
        });
      }
    });
  }

  @override
  Future<GroupModel> joinGroupByToken({
    required String tokenOrLink,
    required UserProfile user,
  }) async {
    final token = InviteLinkHelper.extractToken(tokenOrLink);
    if (token == null || token.length < 8) {
      throw const GroupServiceException(
        'Please enter a valid invite code or invite link.',
      );
    }

    final inviteRef = _firestore.collection('invites').doc(token);
    final now = DateTime.now();

    try {
      return await _firestore.runTransaction((tx) async {
        final inviteSnap = await tx.get(inviteRef);
        final inviteData = inviteSnap.data();
        if (!inviteSnap.exists || inviteData == null) {
          throw const GroupServiceException(
            'This invite code is invalid or no longer available.',
          );
        }

        final invite = GroupInvite.fromMap(inviteData, token: inviteSnap.id);
        final groupRef = _firestore.collection('groups').doc(invite.groupId);

        if (invite.revoked) {
          throw const GroupServiceException(
            'This invitation has been revoked.',
          );
        }
        if (!invite.expiresAt.isAfter(now)) {
          throw const GroupServiceException('This invitation has expired.');
        }
        if (invite.usedBy.contains(user.uid)) {
          throw const GroupServiceException(
            'You have already redeemed this invitation.',
          );
        }
        if (invite.maxUses != null && invite.usedBy.length >= invite.maxUses!) {
          throw const GroupServiceException(
            'This invitation has reached its maximum number of uses.',
          );
        }
        if (invite.invitedEmail != null &&
            invite.invitedEmail!.trim().isNotEmpty &&
            invite.invitedEmail!.trim().toLowerCase() !=
                user.email.trim().toLowerCase()) {
          throw const GroupServiceException(
            'This invitation is restricted to a different email address.',
          );
        }

        final newMember = _safeMemberFromProfile(user, joinedAt: now);

        tx.update(inviteRef, {
          'usedBy': FieldValue.arrayUnion([user.uid]),
        });
        tx.update(groupRef, {
          'memberIds': FieldValue.arrayUnion([user.uid]),
          'members.${user.uid}': newMember.toMap(),
          'lastJoinedInviteToken': token,
          'updatedAt': Timestamp.fromDate(now),
        });

        // Return an initial model; the active Firestore snapshot listener will
        // immediately stream the authoritative group state once joined.
        return GroupModel(
          id: invite.groupId,
          name: invite.groupName,
          createdBy: invite.createdBy,
          activeInviteToken: token,
          memberIds: [user.uid],
          members: [newMember],
          createdAt: now,
          updatedAt: now,
        );
      });
    } on GroupServiceException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const GroupServiceException(
          'Unable to join group. The invite may be expired, revoked, or restricted to another email.',
        );
      }
      throw GroupServiceException(
        e.message ?? 'Could not join group. Please try again.',
      );
    }
  }
}
