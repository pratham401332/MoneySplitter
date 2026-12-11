import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/expense_models.dart';
import '../providers/group_provider.dart';
import '../services/settlement_engine.dart';

class SettlementScreen extends ConsumerWidget {
  const SettlementScreen({super.key});

  static const Color orange = Color(0xFFF97316);
  static const Color charcoal = Color(0xFF0F172A);

  Future<void> _launchUPI(
    BuildContext context,
    String upiId,
    String name,
    double amount,
    String purpose,
  ) async {
    final encodedName = Uri.encodeComponent(name);
    final encodedPurpose = Uri.encodeComponent(purpose);
    final uri = Uri.parse(
      'upi://pay?pa=$upiId&pn=$encodedName&am=${amount.toStringAsFixed(2)}&cu=INR&tn=$encodedPurpose',
    );

    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Unable to open the UPI app. Please copy the UPI ID manually.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupState = ref.watch(groupProvider);
    final membersById = {
      for (final member in groupState.members) member.id: member,
    };
    final netBalances = SettlementEngine.computeNetBalancesPaise(
      groupState.members,
      groupState.expenses,
      settlements: groupState.settlements,
    );
    final transactions = SettlementEngine.calculateOptimalSettlementsPaise(
      netBalances,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Settle Up',
          style: GoogleFonts.spaceGrotesk(
            fontWeight: FontWeight.w800,
            color: charcoal,
          ),
        ),
      ),
      body: transactions.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 60,
                      color: Colors.green[400],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Everything is settled!',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: charcoal,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No outstanding balances remain in this group.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.spaceGrotesk(
                        color: Colors.grey[600],
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: transactions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                final tx = transactions[index];
                final fromMember =
                    membersById[tx.debtorId] ??
                    Member(id: tx.debtorId, name: 'Unknown');
                final toMember =
                    membersById[tx.creditorId] ??
                    Member(id: tx.creditorId, name: 'Unknown');

                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(8),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'OWES',
                                  style: GoogleFonts.spaceGrotesk(
                                    color: Colors.grey[400],
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  fromMember.name,
                                  style: GoogleFonts.spaceGrotesk(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    color: charcoal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF111827),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '₹${tx.amount.toStringAsFixed(2)}',
                                  style: GoogleFonts.spaceGrotesk(
                                    color: orange,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white54,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'GETS BACK',
                                  style: GoogleFonts.spaceGrotesk(
                                    color: Colors.grey[400],
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  toMember.name,
                                  textAlign: TextAlign.end,
                                  style: GoogleFonts.spaceGrotesk(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    color: charcoal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (toMember.upiId != null &&
                          toMember.upiId!.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Divider(color: Color(0xFFE5E7EB)),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => _launchUPI(
                              context,
                              toMember.upiId!,
                              toMember.name,
                              tx.amount,
                              'Settlement for ${groupState.groupName}',
                            ),
                            icon: const Icon(
                              Icons.payment_rounded,
                              color: Colors.white,
                            ),
                            label: Text(
                              'Pay ${toMember.name} via UPI',
                              style: GoogleFonts.spaceGrotesk(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: orange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}
