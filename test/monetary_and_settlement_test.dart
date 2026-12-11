import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_splitter/models/expense_models.dart';
import 'package:money_splitter/services/firestore_group_service.dart';
import 'package:money_splitter/services/settlement_engine.dart';

void main() {
  group('Monetary helpers (integer paise)', () {
    test('rupeesToPaise and paiseToRupees convert accurately', () {
      expect(rupeesToPaise(19.99), 1999);
      expect(rupeesToPaise(0.1 + 0.2), 30);
      expect(paiseToRupees(1999), 19.99);
      expect(formatPaise(12550), '₹125.50');
      expect(formatPaise(-505), '-₹5.05');
    });

    test('splitPaiseEqually distributes remainder without precision loss', () {
      final shares = splitPaiseEqually(10000, ['u1', 'u2', 'u3']);
      expect(shares['u1'], 3334);
      expect(shares['u2'], 3333);
      expect(shares['u3'], 3333);
      expect(shares.values.reduce((a, b) => a + b), 10000);
    });

    test('splitPaiseEqually handles empty members and negative input', () {
      expect(splitPaiseEqually(1000, []), isEmpty);
      expect(() => splitPaiseEqually(-100, ['u1']), throwsArgumentError);
    });
  });

  group('Firestore model serialization', () {
    test('UserProfile toMap/fromMap round-trip', () {
      final now = DateTime(2026, 12, 10, 12, 0);
      final profile = UserProfile(
        uid: 'uid_1',
        name: 'Aarav',
        email: 'aarav@example.com',
        upiId: 'aarav@upi',
        updatedAt: now,
      );

      final map = profile.toMap();
      expect(map['updatedAt'], isA<Timestamp>());

      final decoded = UserProfile.fromMap(map);
      expect(decoded.uid, 'uid_1');
      expect(decoded.name, 'Aarav');
      expect(decoded.email, 'aarav@example.com');
      expect(decoded.upiId, 'aarav@upi');
      expect(decoded.updatedAt, now);
    });

    test(
      'Expense toMap/fromMap stores paise and decodes legacy double maps',
      () {
        final date = DateTime(2026, 12, 10, 14, 30);
        final expense = Expense(
          id: 'exp_1',
          description: 'Dinner',
          totalAmountPaise: 10000,
          payerId: 'u1',
          sharesPaise: const {'u1': 3334, 'u2': 3333, 'u3': 3333},
          category: 'Food',
          date: date,
          createdBy: 'u1',
        );

        final map = expense.toMap();
        expect(map['totalAmountPaise'], 10000);
        expect(map['sharesPaise'], {'u1': 3334, 'u2': 3333, 'u3': 3333});

        final decoded = Expense.fromMap(map);
        expect(decoded.totalAmountPaise, 10000);
        expect(decoded.totalAmount, 100.0);
        expect(decoded.sharesPaise['u1'], 3334);
        expect(decoded.createdBy, 'u1');

        final legacyDecoded = Expense.fromMap({
          'id': 'exp_legacy',
          'description': 'Cab',
          'totalAmount': 250.50,
          'payerId': 'u2',
          'shares': {'u1': 125.25, 'u2': 125.25},
          'category': 'Travel',
          'date': date.toIso8601String(),
        });
        expect(legacyDecoded.totalAmountPaise, 25050);
        expect(legacyDecoded.sharesPaise, {'u1': 12525, 'u2': 12525});
      },
    );

    test('RecordedSettlement and GroupModel toMap/fromMap round-trip', () {
      final now = DateTime(2026, 12, 10, 15, 0);
      final settlement = RecordedSettlement(
        id: 'set_1',
        debtorId: 'u2',
        creditorId: 'u1',
        amountPaise: 5000,
        note: 'Paid via UPI',
        recordedBy: 'u2',
        settledAt: now,
      );
      final decodedSettlement = RecordedSettlement.fromMap(settlement.toMap());
      expect(decodedSettlement.amountPaise, 5000);
      expect(decodedSettlement.amount, 50.0);
      expect(decodedSettlement.note, 'Paid via UPI');

      final group = GroupModel(
        id: 'grp_1',
        name: 'Goa Trip',
        createdBy: 'u1',
        activeInviteToken: 'TOKEN1234',
        memberIds: const ['u1', 'u2'],
        members: [
          Member(id: 'u1', name: 'Aarav', email: 'a@example.com'),
          Member(id: 'u2', name: 'Diya', upiId: 'diya@upi'),
        ],
        createdAt: now,
        updatedAt: now,
      );
      final decodedGroup = GroupModel.fromMap(group.toMap());
      expect(decodedGroup.id, 'grp_1');
      expect(decodedGroup.name, 'Goa Trip');
      expect(decodedGroup.memberIds, ['u1', 'u2']);
      expect(decodedGroup.members.length, 2);
      expect(
        decodedGroup.members.firstWhere((m) => m.id == 'u2').upiId,
        'diya@upi',
      );
    });

    test('fromMap applies safe defaults to absent optional fields', () {
      final now = DateTime(2026, 12, 10, 15, 0);
      final profile = UserProfile.fromMap({
        'uid': 'u1',
        'name': 'Aarav',
        'email': 'aarav@example.com',
      });
      expect(profile.upiId, isNull);

      final member = Member.fromMap({'id': 'u1', 'name': 'Aarav'});
      expect(member.upiId, isNull);
      expect(member.email, isNull);
      expect(member.joinedAt, isNull);

      final expense = Expense.fromMap({
        'id': 'exp_legacy',
        'description': 'Old expense',
        'payerId': 'u1',
        'date': Timestamp.fromDate(now),
      });
      expect(expense.totalAmountPaise, 0);
      expect(expense.sharesPaise, isEmpty);
      expect(expense.category, 'Other');
      expect(expense.createdBy, isNull);
      expect(expense.updatedAt, isNull);

      final settlement = RecordedSettlement.fromMap({
        'id': 'set_legacy',
        'debtorId': 'u2',
        'creditorId': 'u1',
        'amount': 25.50,
        'recordedBy': 'u2',
        'settledAt': Timestamp.fromDate(now),
      });
      expect(settlement.amountPaise, 2550);
      expect(settlement.note, isNull);

      final invite = GroupInvite.fromMap({
        'token': 'LEGACYTOKEN',
        'groupId': 'grp_1',
        'groupName': 'Trip',
        'createdBy': 'u1',
        'expiresAt': Timestamp.fromDate(now),
        'createdAt': Timestamp.fromDate(now),
      });
      expect(invite.invitedEmail, isNull);
      expect(invite.usedBy, isEmpty);
      expect(invite.maxUses, isNull);
      expect(invite.revoked, isFalse);

      final group = GroupModel.fromMap({
        'id': 'grp_legacy',
        'name': 'Old group',
        'createdBy': 'u1',
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      });
      expect(group.activeInviteToken, isNull);
      expect(group.memberIds, isEmpty);
      expect(group.members, isEmpty);
    });

    test('GroupInvite validates expiry, revocation, email lock, and reuse', () {
      final now = DateTime(2026, 12, 10, 12, 0);
      final invite = GroupInvite(
        token: 'SECURETOKEN1',
        groupId: 'grp_1',
        groupName: 'Goa Trip',
        createdBy: 'u1',
        invitedEmail: 'friend@example.com',
        usedBy: const ['u_prev'],
        maxUses: 2,
        expiresAt: now.add(const Duration(days: 1)),
        revoked: false,
        createdAt: now,
      );

      expect(
        invite.isValidFor(uid: 'u2', email: 'FRIEND@example.com', now: now),
        isTrue,
      );
      expect(
        invite.isValidFor(uid: 'u2', email: 'other@example.com', now: now),
        isFalse,
      );
      expect(
        invite.isValidFor(uid: 'u_prev', email: 'friend@example.com', now: now),
        isFalse,
      );
      expect(
        invite.isValidFor(
          uid: 'u2',
          email: 'friend@example.com',
          now: now.add(const Duration(days: 2)),
        ),
        isFalse,
      );

      final revokedInvite = GroupInvite.fromMap({
        ...invite.toMap(),
        'revoked': true,
      });
      expect(
        revokedInvite.isValidFor(
          uid: 'u2',
          email: 'friend@example.com',
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('SettlementEngine (paise + recorded settlements)', () {
    final members = [
      Member(id: 'u1', name: 'Aarav'),
      Member(id: 'u2', name: 'Diya'),
      Member(id: 'u3', name: 'Kabir'),
    ];

    test(
      'computes exact paise balances and minimum cash flow transactions',
      () {
        final expenses = [
          Expense(
            id: 'e1',
            description: 'Lunch',
            totalAmountPaise: 10000,
            payerId: 'u1',
            sharesPaise: splitPaiseEqually(10000, ['u1', 'u2', 'u3']),
            category: 'Food',
            date: DateTime(2026, 12, 10),
          ),
        ];

        final balances = SettlementEngine.computeNetBalancesPaise(
          members,
          expenses,
        );
        expect(balances['u1'], 6666); // paid 10000 - share 3334
        expect(balances['u2'], -3333);
        expect(balances['u3'], -3333);

        final txs = SettlementEngine.calculateOptimalSettlementsPaise(balances);
        expect(txs.length, 2);
        expect(txs.fold<int>(0, (acc, tx) => acc + tx.amountPaise), 6666);
      },
    );

    test('applies partial and full recorded settlements', () {
      final expenses = [
        Expense(
          id: 'e1',
          description: 'Hotel',
          totalAmountPaise: 30000,
          payerId: 'u1',
          sharesPaise: const {'u1': 10000, 'u2': 10000, 'u3': 10000},
          category: 'Hotel',
          date: DateTime(2026, 12, 10),
        ),
      ];

      final partialSettlements = [
        RecordedSettlement(
          id: 's1',
          debtorId: 'u2',
          creditorId: 'u1',
          amountPaise: 4000,
          recordedBy: 'u2',
          settledAt: DateTime(2026, 12, 10),
        ),
      ];

      final balancesAfterPartial = SettlementEngine.computeNetBalancesPaise(
        members,
        expenses,
        settlements: partialSettlements,
      );
      expect(balancesAfterPartial['u1'], 16000);
      expect(balancesAfterPartial['u2'], -6000);
      expect(balancesAfterPartial['u3'], -10000);

      final txsPartial = SettlementEngine.calculateOptimalSettlementsPaise(
        balancesAfterPartial,
      );
      expect(txsPartial.length, 2);
      expect(
        txsPartial.firstWhere((t) => t.debtorId == 'u3').amountPaise,
        10000,
      );
      expect(
        txsPartial.firstWhere((t) => t.debtorId == 'u2').amountPaise,
        6000,
      );

      final fullSettlements = [
        ...partialSettlements,
        RecordedSettlement(
          id: 's2',
          debtorId: 'u2',
          creditorId: 'u1',
          amountPaise: 6000,
          recordedBy: 'u2',
          settledAt: DateTime(2026, 12, 10),
        ),
        RecordedSettlement(
          id: 's3',
          debtorId: 'u3',
          creditorId: 'u1',
          amountPaise: 10000,
          recordedBy: 'u3',
          settledAt: DateTime(2026, 12, 10),
        ),
      ];

      final balancesSettled = SettlementEngine.computeNetBalancesPaise(
        members,
        expenses,
        settlements: fullSettlements,
      );
      expect(balancesSettled, {'u1': 0, 'u2': 0, 'u3': 0});
      expect(
        SettlementEngine.calculateOptimalSettlementsPaise(balancesSettled),
        isEmpty,
      );
    });

    test('preserves legacy rupee adapters', () {
      final expenses = [
        Expense(
          id: 'e1',
          description: 'Coffee',
          totalAmount: 200.0,
          payerId: 'u1',
          shares: const {'u1': 100.0, 'u2': 100.0},
          category: 'Food',
          date: DateTime(2026, 12, 10),
        ),
      ];
      final rupeeBalances = SettlementEngine.computeNetBalances(
        members,
        expenses,
      );
      expect(rupeeBalances['u1'], 100.0);
      expect(rupeeBalances['u2'], -100.0);

      final txs = SettlementEngine.calculateOptimalSettlements(rupeeBalances);
      expect(txs.length, 1);
      expect(txs.first.debtorId, 'u2');
      expect(txs.first.creditorId, 'u1');
      expect(txs.first.amount, 100.0);
    });
  });

  group('InviteLinkHelper', () {
    test('builds and extracts invite tokens from raw codes and URLs', () {
      const token = 'AB12CD34EF56';
      final link = InviteLinkHelper.buildInviteLink(token);
      expect(link, 'moneysplitter://join?token=AB12CD34EF56');

      expect(InviteLinkHelper.extractToken(link), token);
      expect(
        InviteLinkHelper.extractToken('moneysplitter://join?code=ab12cd34ef56'),
        token,
      );
      expect(InviteLinkHelper.extractToken(' ab12 cd34ef56 '), token);
      expect(InviteLinkHelper.extractToken('   '), isNull);
    });
  });
}
