import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/expense_models.dart';
import '../services/auth_service.dart';
import '../services/firestore_group_service.dart';
import '../services/settlement_engine.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  return FirebaseAuthService();
});

final authStateProvider = StreamProvider<AuthSession?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

final currentUserProfileProvider = StreamProvider<UserProfile?>((ref) {
  final authState = ref.watch(authStateProvider);
  return switch (authState) {
    AsyncData(value: final session?) =>
      ref.watch(authServiceProvider).watchUserProfile(session.uid),
    _ => Stream.value(null),
  };
});

final groupServiceProvider = Provider<GroupService>((ref) {
  return FirestoreGroupService();
});

class GroupState {
  final String? groupId;
  final String groupName;
  final String? createdBy;
  final String? activeInviteToken;
  final List<Member> members;
  final List<Expense> expenses;
  final List<RecordedSettlement> settlements;
  final List<GroupModel> userGroups;
  final String? pendingInviteToken;
  final bool isLoadingGroups;
  final bool isLoadingExpenses;
  final bool isMutating;
  final String? errorMessage;

  const GroupState({
    this.groupId,
    this.groupName = '',
    this.createdBy,
    this.activeInviteToken,
    this.members = const [],
    this.expenses = const [],
    this.settlements = const [],
    this.userGroups = const [],
    this.pendingInviteToken,
    this.isLoadingGroups = false,
    this.isLoadingExpenses = false,
    this.isMutating = false,
    this.errorMessage,
  });

  GroupState copyWith({
    String? groupId,
    bool clearGroupId = false,
    String? groupName,
    String? createdBy,
    bool clearCreatedBy = false,
    String? activeInviteToken,
    bool clearActiveInviteToken = false,
    List<Member>? members,
    List<Expense>? expenses,
    List<RecordedSettlement>? settlements,
    List<GroupModel>? userGroups,
    String? pendingInviteToken,
    bool clearPendingInviteToken = false,
    bool? isLoadingGroups,
    bool? isLoadingExpenses,
    bool? isMutating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GroupState(
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      groupName: groupName ?? this.groupName,
      createdBy: clearCreatedBy ? null : (createdBy ?? this.createdBy),
      activeInviteToken: clearActiveInviteToken
          ? null
          : (activeInviteToken ?? this.activeInviteToken),
      members: members ?? this.members,
      expenses: expenses ?? this.expenses,
      settlements: settlements ?? this.settlements,
      userGroups: userGroups ?? this.userGroups,
      pendingInviteToken: clearPendingInviteToken
          ? null
          : (pendingInviteToken ?? this.pendingInviteToken),
      isLoadingGroups: isLoadingGroups ?? this.isLoadingGroups,
      isLoadingExpenses: isLoadingExpenses ?? this.isLoadingExpenses,
      isMutating: isMutating ?? this.isMutating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class GroupNotifier extends Notifier<GroupState> {
  StreamSubscription<List<GroupModel>>? _userGroupsSub;
  StreamSubscription<GroupModel?>? _activeGroupSub;
  StreamSubscription<List<Expense>>? _activeExpensesSub;
  String? _activeExpenseGroupId;
  bool _disposed = false;
  String? _bufferedPendingToken;

  @override
  GroupState build() {
    _disposed = false;
    _cancelSubscriptions();

    ref.onDispose(() {
      _disposed = true;
      _cancelSubscriptions();
    });

    final authState = ref.watch(authStateProvider);
    final session = switch (authState) {
      AsyncData(value: final s) => s,
      _ => null,
    };

    if (session == null) {
      return GroupState(pendingInviteToken: _bufferedPendingToken);
    }

    final groupService = ref.watch(groupServiceProvider);
    _userGroupsSub = groupService
        .watchUserGroups(session.uid)
        .listen(
          (groups) {
            if (_disposed) return;
            GroupModel? activeMatch;
            if (state.groupId != null) {
              for (final g in groups) {
                if (g.id == state.groupId) {
                  activeMatch = g;
                  break;
                }
              }
            }
            state = state.copyWith(
              userGroups: groups,
              isLoadingGroups: false,
              clearError: true,
              groupName: activeMatch?.name,
              createdBy: activeMatch?.createdBy,
              activeInviteToken: activeMatch?.activeInviteToken,
              clearActiveInviteToken:
                  activeMatch != null && activeMatch.activeInviteToken == null,
              members: activeMatch?.members,
            );
          },
          onError: (_) {
            if (_disposed) return;
            state = state.copyWith(
              isLoadingGroups: false,
              errorMessage: 'Could not load your groups.',
            );
          },
        );

    return GroupState(
      isLoadingGroups: true,
      pendingInviteToken: _bufferedPendingToken,
    );
  }

  void _cancelSubscriptions() {
    _userGroupsSub?.cancel();
    _userGroupsSub = null;
    _activeGroupSub?.cancel();
    _activeGroupSub = null;
    _activeExpensesSub?.cancel();
    _activeExpensesSub = null;
    _activeExpenseGroupId = null;
  }

  UserProfile? _resolveCurrentUserProfile() {
    final profile = switch (ref.read(currentUserProfileProvider)) {
      AsyncData(value: final p) => p,
      _ => null,
    };
    if (profile != null) return profile;

    final session = switch (ref.read(authStateProvider)) {
      AsyncData(value: final s) => s,
      _ => null,
    };
    if (session == null) return null;

    return UserProfile(
      uid: session.uid,
      name:
          (session.displayName != null &&
              session.displayName!.trim().isNotEmpty)
          ? session.displayName!.trim()
          : (session.email.contains('@')
                ? session.email.split('@').first
                : 'User'),
      email: session.email,
      updatedAt: DateTime.now(),
    );
  }

  void setPendingInviteToken(String? tokenOrLink) {
    final extracted = tokenOrLink == null
        ? null
        : InviteLinkHelper.extractToken(tokenOrLink);
    _bufferedPendingToken = extracted;
    if (_disposed) return;
    if (extracted == null) {
      state = state.copyWith(clearPendingInviteToken: true);
    } else {
      state = state.copyWith(pendingInviteToken: extracted);
    }
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  void selectGroup(String groupId) {
    _activeGroupSub?.cancel();
    _activeExpensesSub?.cancel();
    _activeExpensesSub = null;
    _activeExpenseGroupId = null;

    GroupModel? initial;
    for (final g in state.userGroups) {
      if (g.id == groupId) {
        initial = g;
        break;
      }
    }

    state = state.copyWith(
      groupId: groupId,
      groupName: initial?.name ?? state.groupName,
      createdBy: initial?.createdBy,
      activeInviteToken: initial?.activeInviteToken,
      clearActiveInviteToken: initial?.activeInviteToken == null,
      members: initial?.members ?? state.members,
      expenses: const [],
      settlements: const [],
      isLoadingExpenses: true,
      clearError: true,
    );

    final groupService = ref.read(groupServiceProvider);
    _activeExpenseGroupId = groupId;
    _activeExpensesSub = groupService
        .watchExpenses(groupId)
        .listen(
          (expenses) {
            if (_disposed || _activeExpenseGroupId != groupId) return;
            state = state.copyWith(
              expenses: expenses,
              isLoadingExpenses: false,
              clearError: true,
            );
          },
          onError: (_) {
            if (_disposed || _activeExpenseGroupId != groupId) return;
            state = state.copyWith(
              isLoadingExpenses: false,
              errorMessage: 'Unable to sync group expenses.',
            );
          },
        );

    _activeGroupSub = groupService
        .watchGroup(groupId)
        .listen(
          (group) {
            if (_disposed || group == null) return;
            state = state.copyWith(
              groupId: group.id,
              groupName: group.name,
              createdBy: group.createdBy,
              activeInviteToken: group.activeInviteToken,
              clearActiveInviteToken: group.activeInviteToken == null,
              members: group.members,
            );
          },
          onError: (_) {
            if (_disposed) return;
            state = state.copyWith(
              errorMessage: 'Unable to sync group updates.',
            );
          },
        );
  }

  Future<GroupModel?> createGroup(String name) async {
    final user = _resolveCurrentUserProfile();
    if (user == null) {
      state = state.copyWith(errorMessage: 'Please sign in first.');
      return null;
    }

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final created = await ref
          .read(groupServiceProvider)
          .createGroup(name: name, creator: user);
      if (_disposed) return created;

      final updatedGroups = [
        created,
        ...state.userGroups.where((g) => g.id != created.id),
      ];
      state = state.copyWith(isMutating: false, userGroups: updatedGroups);
      selectGroup(created.id);
      return created;
    } on GroupServiceException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isMutating: false, errorMessage: e.message);
      }
      return null;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not create group. Please try again.',
        );
      }
      return null;
    }
  }

  Future<GroupModel?> joinGroup(String tokenOrLink) async {
    final user = _resolveCurrentUserProfile();
    if (user == null) {
      state = state.copyWith(errorMessage: 'Please sign in first.');
      return null;
    }

    final token = InviteLinkHelper.extractToken(tokenOrLink);
    if (token == null || token.length < 8) {
      state = state.copyWith(
        errorMessage: 'Please enter a valid invite code or invite link.',
      );
      return null;
    }

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final groupService = ref.read(groupServiceProvider);

      // If the user already belongs to this group, open it directly without
      // redeeming the invite token a second time.
      final invite = await groupService.getInvite(token);
      if (invite != null) {
        for (final g in state.userGroups) {
          if (g.id == invite.groupId) {
            _bufferedPendingToken = null;
            if (!_disposed) {
              state = state.copyWith(
                isMutating: false,
                clearPendingInviteToken: true,
              );
              selectGroup(g.id);
            }
            return g;
          }
        }
      }

      final joined = await groupService.joinGroupByToken(
        tokenOrLink: token,
        user: user,
      );

      _bufferedPendingToken = null;
      if (_disposed) return joined;

      final updatedGroups = [
        joined,
        ...state.userGroups.where((g) => g.id != joined.id),
      ];
      state = state.copyWith(
        isMutating: false,
        userGroups: updatedGroups,
        clearPendingInviteToken: true,
      );
      selectGroup(joined.id);
      return joined;
    } on GroupServiceException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isMutating: false, errorMessage: e.message);
      }
      return null;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not join group. Please try again.',
        );
      }
      return null;
    }
  }

  Future<GroupInvite?> createInvite({
    String? invitedEmail,
    int? maxUses,
  }) async {
    final groupId = state.groupId;
    final user = _resolveCurrentUserProfile();
    if (groupId == null || user == null) return null;

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final invite = await ref
          .read(groupServiceProvider)
          .createInvite(
            groupId: groupId,
            groupName: state.groupName,
            createdByUid: user.uid,
            invitedEmail: invitedEmail,
            maxUses: maxUses,
          );
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          activeInviteToken: invite.token,
        );
      }
      return invite;
    } on GroupServiceException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isMutating: false, errorMessage: e.message);
      }
      return null;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not generate invite. Please try again.',
        );
      }
      return null;
    }
  }

  Future<GroupInvite?> fetchActiveInvite() async {
    final token = state.activeInviteToken;
    if (token == null || token.isEmpty) return null;
    try {
      return await ref.read(groupServiceProvider).getInvite(token);
    } catch (_) {
      return null;
    }
  }

  Future<void> revokeActiveInvite() async {
    final groupId = state.groupId;
    final token = state.activeInviteToken;
    if (groupId == null || token == null) return;

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await ref
          .read(groupServiceProvider)
          .revokeInvite(token: token, groupId: groupId);
      if (!_disposed) {
        state = state.copyWith(isMutating: false, clearActiveInviteToken: true);
      }
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not revoke invite. Please try again.',
        );
      }
    }
  }

  String _generateId() {
    return DateTime.now().millisecondsSinceEpoch.toString() +
        Random().nextInt(1000).toString();
  }

  void setGroupName(String name) {
    state = state.copyWith(groupName: name);
  }

  void addMember(String name, String? upiId) {
    final member = Member(
      id: _generateId(),
      name: name,
      upiId: (upiId != null && upiId.trim().isNotEmpty) ? upiId.trim() : null,
    );
    state = state.copyWith(members: [...state.members, member]);
  }

  Future<bool> addExpense(Expense expense) async {
    final groupId = state.groupId;
    if (groupId == null) {
      state = state.copyWith(errorMessage: 'Please select a group first.');
      return false;
    }

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await ref
          .read(groupServiceProvider)
          .addExpense(groupId: groupId, expense: expense);
      if (!_disposed) state = state.copyWith(isMutating: false);
      return true;
    } on GroupServiceException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isMutating: false, errorMessage: e.message);
      }
      return false;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not save expense. Please try again.',
        );
      }
      return false;
    }
  }

  Future<bool> updateExpense(Expense expense) async {
    final groupId = state.groupId;
    if (groupId == null) {
      state = state.copyWith(errorMessage: 'Please select a group first.');
      return false;
    }

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await ref
          .read(groupServiceProvider)
          .updateExpense(groupId: groupId, expense: expense);
      if (!_disposed) state = state.copyWith(isMutating: false);
      return true;
    } on GroupServiceException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isMutating: false, errorMessage: e.message);
      }
      return false;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not update expense. Please try again.',
        );
      }
      return false;
    }
  }

  Future<bool> deleteExpense(String expenseId) async {
    final groupId = state.groupId;
    if (groupId == null) {
      state = state.copyWith(errorMessage: 'Please select a group first.');
      return false;
    }

    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await ref
          .read(groupServiceProvider)
          .deleteExpense(groupId: groupId, expenseId: expenseId);
      if (!_disposed) state = state.copyWith(isMutating: false);
      return true;
    } on GroupServiceException catch (e) {
      if (!_disposed) {
        state = state.copyWith(isMutating: false, errorMessage: e.message);
      }
      return false;
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          isMutating: false,
          errorMessage: 'Could not delete expense. Please try again.',
        );
      }
      return false;
    }
  }

  /// Returns optimal settlement transactions using the MCF algorithm.
  List<SettlementTransaction> getOptimalSettlements() {
    final netBalances = SettlementEngine.computeNetBalancesPaise(
      state.members,
      state.expenses,
      settlements: state.settlements,
    );
    return SettlementEngine.calculateOptimalSettlementsPaise(netBalances);
  }
}

final groupProvider = NotifierProvider<GroupNotifier, GroupState>(() {
  return GroupNotifier();
});
