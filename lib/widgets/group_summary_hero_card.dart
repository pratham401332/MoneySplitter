import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/expense_models.dart';
import '../providers/group_provider.dart';
import '../screens/add_spending_screen.dart';
import '../screens/settlement_screen.dart';
import '../services/settlement_engine.dart';

class GroupSummaryHeroCard extends ConsumerWidget {
  const GroupSummaryHeroCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groupState = ref.watch(groupProvider);
    final members = groupState.members;
    final expenses = groupState.expenses;

    if (members.isEmpty) return const SizedBox.shrink();

    final currentUserId = ref.watch(authStateProvider).asData?.value?.uid;

    // Calculate total group spend
    final totalSpendPaise = expenses.fold<int>(
      0,
      (sum, item) => sum + item.totalAmountPaise,
    );
    final balances = SettlementEngine.computeNetBalancesPaise(
      members,
      expenses,
      settlements: groupState.settlements,
    );
    final netBalancePaise = currentUserId == null
        ? 0
        : (balances[currentUserId] ?? 0);

    // Balance chip colors
    const Color orange = Color(0xFFF97316);
    const Color coral = Color(0xFFF43F5E);
    const Color mint = Color(0xFF10B981);

    Color netBgColor = Colors.white.withAlpha(30);
    IconData netIcon = Icons.check_circle_outline;
    String netText = 'Settled up ✓';
    Color netTextColor = Colors.white70;

    if (netBalancePaise > 0) {
      netBgColor = mint;
      netIcon = Icons.arrow_upward_rounded;
      netText = '+ ${formatPaise(netBalancePaise)}';
      netTextColor = Colors.white;
    } else if (netBalancePaise < 0) {
      netBgColor = coral;
      netIcon = Icons.arrow_downward_rounded;
      netText = '− ${formatPaise(netBalancePaise.abs())}';
      netTextColor = Colors.white;
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF111827), // Jet Black
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: orange.withAlpha(80), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: orange.withAlpha(60),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Title Row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: orange.withAlpha(30),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: orange.withAlpha(80)),
                  ),
                  child: Text(
                    groupState.groupName.isNotEmpty
                        ? groupState.groupName
                        : 'Group',
                    style: GoogleFonts.spaceGrotesk(
                      color: orange,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '${expenses.length} expenses',
                  style: GoogleFonts.spaceGrotesk(
                    color: Colors.white38,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Metrics Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Total Spend
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Group Spend',
                        style: GoogleFonts.spaceGrotesk(
                          color: Colors.white54,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        formatPaise(totalSpendPaise),
                        style: GoogleFonts.spaceGrotesk(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // Net Balance Chip
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Your Balance',
                      style: GoogleFonts.spaceGrotesk(
                        color: Colors.white54,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: netBgColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(netIcon, color: netTextColor, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            netText,
                            style: GoogleFonts.spaceGrotesk(
                              color: netTextColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 22),
            // Divider
            Container(height: 1, color: Colors.white.withAlpha(15)),
            const SizedBox(height: 18),
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AddSpendingScreen(),
                      ),
                    ),
                    icon: const Icon(
                      Icons.add_rounded,
                      color: Colors.black,
                      size: 20,
                    ),
                    label: Text(
                      'Add Expense',
                      style: GoogleFonts.spaceGrotesk(
                        color: Colors.black,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orange,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const SettlementScreen(),
                      ),
                    ),
                    icon: const Icon(
                      Icons.handshake_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                    label: Text(
                      'Settle Up',
                      style: GoogleFonts.spaceGrotesk(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withAlpha(80),
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
