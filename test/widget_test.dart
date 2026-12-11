import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_splitter/main.dart';
import 'package:money_splitter/models/expense_models.dart';
import 'package:money_splitter/providers/group_provider.dart';
import 'package:money_splitter/services/auth_service.dart';
import 'package:money_splitter/services/firestore_group_service.dart';
import 'package:money_splitter/widgets/group_summary_hero_card.dart';

class _FakeAuthService implements AuthService {
  final _authController = StreamController<AuthSession?>.broadcast();
  final _profileController = StreamController<UserProfile?>.broadcast();

  AuthSession? _session;
  UserProfile? _profile;
  bool _pendingLink = false;

  _FakeAuthService({AuthSession? initialSession}) : _session = initialSession {
    if (_session != null) {
      _profile = UserProfile(
        uid: _session!.uid,
        name: _session!.displayName ?? 'Test User',
        email: _session!.email,
        updatedAt: DateTime(2026, 12, 10),
      );
    }
  }

  @override
  Stream<AuthSession?> get authStateChanges async* {
    yield _session;
    yield* _authController.stream;
  }

  @override
  AuthSession? get currentSession => _session;

  @override
  bool get hasPendingCredentialLink => _pendingLink;

  @override
  Stream<UserProfile?> watchUserProfile(String uid) async* {
    yield _profile;
    yield* _profileController.stream;
  }

  void _emitSession(AuthSession? session) {
    _session = session;
    _authController.add(session);
  }

  @override
  Future<AuthResult> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (password != 'secret123') {
      return const AuthResult.failure(
        'Invalid email or password. Please check your credentials and try again.',
      );
    }
    final session = AuthSession(
      uid: 'uid_email',
      email: email.trim(),
      displayName: 'Test User',
      providerIds: const ['password'],
    );
    _profile = UserProfile(
      uid: session.uid,
      name: 'Test User',
      email: session.email,
      updatedAt: DateTime(2026, 12, 10),
    );
    _emitSession(session);
    return AuthResult.success(session);
  }

  @override
  Future<AuthResult> registerWithEmailAndPassword({
    required String name,
    required String email,
    required String password,
    String? upiId,
  }) async {
    final session = AuthSession(
      uid: 'uid_new',
      email: email.trim(),
      displayName: name.trim(),
      providerIds: const ['password'],
    );
    _profile = UserProfile(
      uid: session.uid,
      name: name.trim(),
      email: session.email,
      upiId: upiId,
      updatedAt: DateTime(2026, 12, 10),
    );
    _emitSession(session);
    return AuthResult.success(session);
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    final session = const AuthSession(
      uid: 'uid_google',
      email: 'google@example.com',
      displayName: 'Google User',
      providerIds: ['google.com'],
    );
    _profile = UserProfile(
      uid: session.uid,
      name: 'Google User',
      email: session.email,
      updatedAt: DateTime(2026, 12, 10),
    );
    _emitSession(session);
    return AuthResult.success(session);
  }

  @override
  Future<AuthResult> linkGoogleAccount() async {
    _pendingLink = false;
    final current = _session!;
    final updated = AuthSession(
      uid: current.uid,
      email: current.email,
      displayName: current.displayName,
      providerIds: [...current.providerIds, 'google.com'],
    );
    _emitSession(updated);
    return AuthResult.success(updated, message: 'Google account linked.');
  }

  @override
  Future<AuthResult> linkEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final current = _session!;
    final updated = AuthSession(
      uid: current.uid,
      email: current.email,
      displayName: current.displayName,
      providerIds: [...current.providerIds, 'password'],
    );
    _emitSession(updated);
    return AuthResult.success(updated, message: 'Email & Password linked.');
  }

  @override
  Future<void> updateUpiId(String? upiId) async {
    if (_profile != null) {
      _profile = _profile!.copyWith(upiId: upiId);
      _profileController.add(_profile);
    }
  }

  @override
  Future<void> signOut() async {
    _pendingLink = false;
    _profile = null;
    _emitSession(null);
  }

  void dispose() {
    _authController.close();
    _profileController.close();
  }
}

class _FakeGroupService implements GroupService {
  final List<Member> additionalMembers;
  final _groupsController = StreamController<List<GroupModel>>.broadcast();
  final Map<String, GroupModel> _groups = {};
  final Map<String, GroupInvite> _invites = {};
  final Map<String, List<Expense>> _expenses = {};
  final Map<String, StreamController<List<Expense>>> _expenseControllers = {};
  int _seq = 0;

  _FakeGroupService({this.additionalMembers = const []});

  @override
  Stream<List<GroupModel>> watchUserGroups(String uid) async* {
    yield _groupsFor(uid);
    yield* _groupsController.stream.map((_) => _groupsFor(uid));
  }

  @override
  Stream<GroupModel?> watchGroup(String groupId) async* {
    yield _groups[groupId];
    yield* _groupsController.stream.map((_) => _groups[groupId]);
  }

  @override
  Stream<List<Expense>> watchExpenses(String groupId) async* {
    final controller = _expenseControllers.putIfAbsent(
      groupId,
      () => StreamController<List<Expense>>.broadcast(),
    );
    yield List.unmodifiable(_expenses[groupId] ?? const []);
    yield* controller.stream;
  }

  void _emitExpenses(String groupId) {
    _expenseControllers[groupId]?.add(
      List.unmodifiable(_expenses[groupId] ?? const []),
    );
  }

  @override
  Future<void> addExpense({
    required String groupId,
    required Expense expense,
  }) async {
    _expenses.putIfAbsent(groupId, () => []).add(expense);
    _emitExpenses(groupId);
  }

  @override
  Future<void> updateExpense({
    required String groupId,
    required Expense expense,
  }) async {
    final expenses = _expenses.putIfAbsent(groupId, () => []);
    final index = expenses.indexWhere((existing) => existing.id == expense.id);
    if (index >= 0) expenses[index] = expense;
    _emitExpenses(groupId);
  }

  @override
  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    _expenses[groupId]?.removeWhere((expense) => expense.id == expenseId);
    _emitExpenses(groupId);
  }

  List<GroupModel> _groupsFor(String uid) =>
      _groups.values.where((g) => g.memberIds.contains(uid)).toList();

  @override
  Future<GroupModel> createGroup({
    required String name,
    required UserProfile creator,
  }) async {
    _seq++;
    final now = DateTime(2026, 12, 10, 16, _seq);
    final group = GroupModel(
      id: 'grp_$_seq',
      name: name.trim(),
      createdBy: creator.uid,
      memberIds: [...additionalMembers.map((member) => member.id), creator.uid],
      members: [
        ...additionalMembers,
        creator.toMember(joinedAt: now),
      ],
      createdAt: now,
      updatedAt: now,
    );
    _groups[group.id] = group;
    _expenses[group.id] = [];
    _groupsController.add(_groups.values.toList());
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
    _seq++;
    final token = 'TOKEN$_seq${'ABCDEFGH'.substring(0, 4)}';
    final now = DateTime.now();
    final invite = GroupInvite(
      token: token,
      groupId: groupId,
      groupName: groupName,
      createdBy: createdByUid,
      invitedEmail: invitedEmail,
      maxUses: maxUses,
      expiresAt: now.add(ttl),
      createdAt: now,
    );
    _invites[token] = invite;
    final group = _groups[groupId];
    if (group != null) {
      _groups[groupId] = GroupModel(
        id: group.id,
        name: group.name,
        createdBy: group.createdBy,
        activeInviteToken: token,
        memberIds: group.memberIds,
        members: group.members,
        createdAt: group.createdAt,
        updatedAt: now,
      );
      _groupsController.add(_groups.values.toList());
    }
    return invite;
  }

  @override
  Future<GroupInvite?> getInvite(String token) async {
    final normalized = InviteLinkHelper.extractToken(token);
    return normalized == null ? null : _invites[normalized];
  }

  @override
  Future<void> revokeInvite({
    required String token,
    required String groupId,
  }) async {
    final existing = _invites[token];
    if (existing != null) {
      _invites[token] = GroupInvite(
        token: existing.token,
        groupId: existing.groupId,
        groupName: existing.groupName,
        createdBy: existing.createdBy,
        invitedEmail: existing.invitedEmail,
        usedBy: existing.usedBy,
        maxUses: existing.maxUses,
        expiresAt: existing.expiresAt,
        revoked: true,
        createdAt: existing.createdAt,
      );
    }
  }

  @override
  Future<GroupModel> joinGroupByToken({
    required String tokenOrLink,
    required UserProfile user,
  }) async {
    final token = InviteLinkHelper.extractToken(tokenOrLink);
    final invite = token == null ? null : _invites[token];
    if (invite == null ||
        !invite.isValidFor(uid: user.uid, email: user.email)) {
      throw const GroupServiceException('Invalid or expired invite.');
    }
    final group = _groups[invite.groupId]!;
    final updated = GroupModel(
      id: group.id,
      name: group.name,
      createdBy: group.createdBy,
      activeInviteToken: group.activeInviteToken,
      memberIds: [...group.memberIds, user.uid],
      members: [...group.members, user.toMember()],
      createdAt: group.createdAt,
      updatedAt: DateTime.now(),
    );
    _groups[group.id] = updated;
    _invites[invite.token] = GroupInvite(
      token: invite.token,
      groupId: invite.groupId,
      groupName: invite.groupName,
      createdBy: invite.createdBy,
      invitedEmail: invite.invitedEmail,
      usedBy: [...invite.usedBy, user.uid],
      maxUses: invite.maxUses,
      expiresAt: invite.expiresAt,
      revoked: invite.revoked,
      createdAt: invite.createdAt,
    );
    _groupsController.add(_groups.values.toList());
    return updated;
  }

  void seedExternalGroup({
    required GroupModel group,
    required GroupInvite invite,
  }) {
    _groups[group.id] = group;
    _invites[invite.token] = invite;
  }

  void seedGroup(GroupModel group) {
    _groups[group.id] = group;
    _expenses[group.id] = [];
  }

  void dispose() {
    _groupsController.close();
    for (final controller in _expenseControllers.values) {
      controller.close();
    }
  }
}

void main() {
  testWidgets('AuthGate shows loading state before auth stream emits', (
    WidgetTester tester,
  ) async {
    final controller = StreamController<AuthSession?>();
    final fakeGroup = _FakeGroupService();
    addTearDown(controller.close);
    addTearDown(fakeGroup.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => controller.stream),
          groupServiceProvider.overrideWithValue(fakeGroup),
        ],
        child: const MoneySplitterApp(),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('Unauthenticated user sees AuthScreen and can sign in', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService();
    final fakeGroup = _FakeGroupService();
    addTearDown(fakeAuth.dispose);
    addTearDown(fakeGroup.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          groupServiceProvider.overrideWithValue(fakeGroup),
        ],
        child: const MoneySplitterApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(find.text('Your Groups'), findsOneWidget);
  });

  testWidgets('Authenticated user sees Groups Hub and can sign out', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      initialSession: const AuthSession(
        uid: 'uid_1',
        email: 'user@example.com',
        displayName: 'Aarav',
        providerIds: ['password'],
      ),
    );
    final fakeGroup = _FakeGroupService();
    addTearDown(fakeAuth.dispose);
    addTearDown(fakeGroup.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          groupServiceProvider.overrideWithValue(fakeGroup),
        ],
        child: const MoneySplitterApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your Groups'), findsOneWidget);

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();

    expect(find.text('Link Google Account'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
  });

  testWidgets('User can create a group and generate an invite token', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      initialSession: const AuthSession(
        uid: 'uid_1',
        email: 'aarav@example.com',
        displayName: 'Aarav',
        providerIds: ['password'],
      ),
    );
    final fakeGroup = _FakeGroupService();
    addTearDown(fakeAuth.dispose);
    addTearDown(fakeGroup.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          groupServiceProvider.overrideWithValue(fakeGroup),
        ],
        child: const MoneySplitterApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Manali Trip');
    await tester.tap(find.text('Create & Open Group →'));
    await tester.pumpAndSettle();

    expect(find.text('Manali Trip'), findsWidgets);

    await tester.tap(find.byTooltip('Members & Invites'));
    await tester.pumpAndSettle();

    expect(find.text('Group Members (1)'), findsOneWidget);
    await tester.tap(find.text('Generate Invite Token'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Invite Code: TOKEN'), findsOneWidget);
  });

  test(
    'GroupNotifier streams and persists expense add, edit, and delete',
    () async {
      final service = _FakeGroupService();
      final authController = StreamController<AuthSession?>.broadcast();
      const session = AuthSession(
        uid: 'uid_1',
        email: 'aarav@example.com',
        displayName: 'Aarav',
        providerIds: ['password'],
      );
      final now = DateTime(2026, 12, 10);
      service.seedGroup(
        GroupModel(
          id: 'grp_expenses',
          name: 'Expenses',
          createdBy: 'uid_1',
          memberIds: const ['uid_1'],
          members: [Member(id: 'uid_1', name: 'Aarav')],
          createdAt: now,
          updatedAt: now,
        ),
      );
      service.seedGroup(
        GroupModel(
          id: 'grp_other',
          name: 'Another Group',
          createdBy: 'uid_1',
          memberIds: const ['uid_1'],
          members: [Member(id: 'uid_1', name: 'Aarav')],
          createdAt: now,
          updatedAt: now,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => authController.stream),
          groupServiceProvider.overrideWithValue(service),
        ],
      );
      final authSubscription = container.listen(
        authStateProvider,
        (_, _) {},
        fireImmediately: true,
      );
      final groupSubscription = container.listen(
        groupProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(service.dispose);
      addTearDown(authController.close);
      addTearDown(groupSubscription.close);
      addTearDown(authSubscription.close);
      addTearDown(container.dispose);
      authController.add(session);
      await Future<void>.delayed(Duration.zero);
      container.read(groupProvider.notifier).selectGroup('grp_expenses');
      expect(container.read(groupProvider).isLoadingExpenses, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(groupProvider).isLoadingExpenses, isFalse);

      final notifier = container.read(groupProvider.notifier);
      final expense = Expense(
        id: 'expense_1',
        description: 'Lunch',
        totalAmountPaise: 2500,
        payerId: 'uid_1',
        sharesPaise: const {'uid_1': 2500},
        category: 'Food',
        date: now,
        createdBy: 'uid_1',
      );
      expect(await notifier.addExpense(expense), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(groupProvider).expenses.single.description,
        'Lunch',
      );

      expect(
        await notifier.updateExpense(expense.copyWith(description: 'Dinner')),
        isTrue,
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(groupProvider).expenses.single.description,
        'Dinner',
      );

      expect(await notifier.deleteExpense(expense.id), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(groupProvider).expenses, isEmpty);

      notifier.selectGroup('grp_other');
      expect(container.read(groupProvider).isLoadingExpenses, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(service._expenseControllers['grp_expenses']!.hasListener, isFalse);
      expect(container.read(groupProvider).groupId, 'grp_other');
      expect(container.read(groupProvider).isLoadingExpenses, isFalse);

      authController.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(groupProvider).groupId, isNull);
      expect(service._expenseControllers['grp_other']!.hasListener, isFalse);
    },
  );

  testWidgets('Your Balance is calculated for the signed-in member', (
    WidgetTester tester,
  ) async {
    final now = DateTime(2026, 12, 10);
    final expense = Expense(
      id: 'expense_1',
      description: 'Lunch',
      totalAmountPaise: 10000,
      payerId: 'uid_1',
      sharesPaise: const {'uid_1': 5000, 'uid_2': 5000},
      category: 'Food',
      date: now,
    );
    final session = const AuthSession(
      uid: 'uid_2',
      email: 'diya@example.com',
      displayName: 'Diya',
      providerIds: ['password'],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(session)),
          groupProvider.overrideWith(
            () => _StaticGroupNotifier(
              GroupState(
                groupName: 'Weekend',
                members: [
                  Member(id: 'uid_1', name: 'Aarav'),
                  Member(id: 'uid_2', name: 'Diya'),
                ],
                expenses: [expense],
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: GroupSummaryHeroCard())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('− ₹50.00'), findsOneWidget);
  });

  testWidgets('User can add, edit, and delete a shared expense', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      initialSession: const AuthSession(
        uid: 'uid_1',
        email: 'aarav@example.com',
        displayName: 'Aarav',
        providerIds: ['password'],
      ),
    );
    final fakeGroup = _FakeGroupService(
      additionalMembers: [Member(id: 'uid_other', name: 'Diya')],
    );
    addTearDown(fakeAuth.dispose);
    addTearDown(fakeGroup.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          groupServiceProvider.overrideWithValue(fakeGroup),
        ],
        child: const MoneySplitterApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Dinner Group');
    await tester.tap(find.text('Create & Open Group →'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Dinner');
    await tester.enterText(find.byType(TextField).at(1), '30.01');
    await tester.ensureVisible(find.text('Save Expense →'));
    await tester.tap(find.text('Save Expense →'));
    await tester.pumpAndSettle();
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.textContaining('Paid by Aarav'), findsOneWidget);
    expect(find.text('₹30.01'), findsWidgets);

    await tester.tap(find.text('Dinner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Dinner Edited');
    await tester.enterText(find.byType(TextField).at(1), '45.55');
    await tester.ensureVisible(find.text('Update Expense →'));
    await tester.tap(find.text('Update Expense →'));
    await tester.pumpAndSettle();
    expect(find.text('Dinner Edited'), findsOneWidget);
    expect(find.text('₹45.55'), findsWidgets);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('No expenses yet'), findsOneWidget);
  });

  testWidgets('User can join a group using an invite link', (
    WidgetTester tester,
  ) async {
    final fakeAuth = _FakeAuthService(
      initialSession: const AuthSession(
        uid: 'uid_2',
        email: 'diya@example.com',
        displayName: 'Diya',
        providerIds: ['password'],
      ),
    );
    final fakeGroup = _FakeGroupService();
    final now = DateTime.now();
    fakeGroup.seedExternalGroup(
      group: GroupModel(
        id: 'grp_ext',
        name: 'Goa Weekend',
        createdBy: 'uid_1',
        activeInviteToken: 'JOINME1234',
        memberIds: const ['uid_1'],
        members: [Member(id: 'uid_1', name: 'Aarav')],
        createdAt: now,
        updatedAt: now,
      ),
      invite: GroupInvite(
        token: 'JOINME1234',
        groupId: 'grp_ext',
        groupName: 'Goa Weekend',
        createdBy: 'uid_1',
        expiresAt: now.add(const Duration(days: 5)),
        createdAt: now,
      ),
    );
    addTearDown(fakeAuth.dispose);
    addTearDown(fakeGroup.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(fakeAuth),
          groupServiceProvider.overrideWithValue(fakeGroup),
        ],
        child: const MoneySplitterApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Join via Invite'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField).first,
      InviteLinkHelper.buildInviteLink('JOINME1234'),
    );
    await tester.tap(find.text('Join Group →'));
    await tester.pumpAndSettle();

    expect(find.text('Goa Weekend'), findsWidgets);
  });
}

class _StaticGroupNotifier extends GroupNotifier {
  final GroupState initialState;

  _StaticGroupNotifier(this.initialState);

  @override
  GroupState build() => initialState;
}
