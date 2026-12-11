import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'dart:math';

import '../providers/group_provider.dart';
import '../models/expense_models.dart';

class AddSpendingScreen extends ConsumerStatefulWidget {
  final Expense? expense;

  const AddSpendingScreen({super.key, this.expense});

  @override
  ConsumerState<AddSpendingScreen> createState() => _AddSpendingScreenState();
}

class _AddSpendingScreenState extends ConsumerState<AddSpendingScreen> {
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();

  String? _selectedPayerId;
  bool _isEqualSplit = true;
  String _selectedCategory = 'Food';
  bool _isInitialized = false;
  final List<String> _categories = [
    'Food',
    'Travel',
    'Bills',
    'Shopping',
    'Entertainment',
    'Hotel',
    'Other',
  ];

  final Set<String> _selectedMembersForEqualSplit = {};
  final Map<String, TextEditingController> _customAmountControllers = {};

  static const orange = Color(0xFFF97316);
  static const charcoal = Color(0xFF0F172A);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeForm();
    });
  }

  void _initializeForm() {
    if (!mounted || _isInitialized) return;
    final state = ref.read(groupProvider);
    final expense = widget.expense;
    final members = state.members;
    final currentUserId = ref.read(authStateProvider).asData?.value?.uid;
    final shareValues = expense?.sharesPaise.values.toList() ?? const <int>[];
    setState(() {
      _isInitialized = true;
      _descriptionController.text = expense?.description ?? '';
      _amountController.text = expense == null
          ? ''
          : expense.totalAmount.toStringAsFixed(2);
      _selectedPayerId =
          expense?.payerId ??
          (currentUserId != null &&
                  members.any((member) => member.id == currentUserId)
              ? currentUserId
              : (members.isEmpty ? null : members.first.id));
      _selectedCategory = expense?.category ?? 'Food';
      _isEqualSplit =
          expense == null ||
          shareValues.isEmpty ||
          shareValues.every((share) => (share - shareValues.first).abs() <= 1);
      for (final member in members) {
        final share = expense?.sharesPaise[member.id] ?? 0;
        if (expense == null || share > 0) {
          _selectedMembersForEqualSplit.add(member.id);
        }
        _customAmountControllers[member.id] = TextEditingController(
          text: (share / 100).toStringAsFixed(2),
        );
      }
    });
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    for (var controller in _customAmountControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _saveExpense() async {
    final description = _descriptionController.text.trim();
    if (description.isEmpty || description.length > 160) {
      _showError('Please enter a description');
      return;
    }

    final totalAmount = double.tryParse(_amountController.text);
    if (totalAmount == null || !totalAmount.isFinite || totalAmount <= 0) {
      _showError('Please enter a valid amount');
      return;
    }
    final totalAmountPaise = rupeesToPaise(totalAmount);
    if (totalAmountPaise <= 0) {
      _showError('Please enter a valid amount');
      return;
    }

    if (_selectedPayerId == null) {
      _showError('Please select a payer');
      return;
    }

    Map<String, int> sharesPaise = {};

    if (_isEqualSplit) {
      if (_selectedMembersForEqualSplit.isEmpty) {
        _showError('Please select at least one member to split with');
        return;
      }
      sharesPaise = splitPaiseEqually(
        totalAmountPaise,
        _selectedMembersForEqualSplit.toList(),
      );
    } else {
      var sumPaise = 0;
      for (var entry in _customAmountControllers.entries) {
        final amount = entry.value.text.trim().isEmpty
            ? 0.0
            : double.tryParse(entry.value.text);
        if (amount == null || !amount.isFinite || amount < 0) {
          _showError('Please enter valid custom share amounts');
          return;
        }
        final amountPaise = rupeesToPaise(amount);
        if (amountPaise > 0) sharesPaise[entry.key] = amountPaise;
        sumPaise += amountPaise;
      }

      if (sumPaise != totalAmountPaise || sharesPaise.isEmpty) {
        _showError(
          'Custom shares sum (${formatPaise(sumPaise)}) does not match total amount (${formatPaise(totalAmountPaise)})',
        );
        return;
      }
    }

    final currentUserId = ref.read(authStateProvider).asData?.value?.uid;
    final existing = widget.expense;
    final expense = Expense(
      id:
          existing?.id ??
          '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(1000)}',
      description: description,
      totalAmountPaise: totalAmountPaise,
      payerId: _selectedPayerId!,
      sharesPaise: sharesPaise,
      category: _selectedCategory,
      date: existing?.date ?? DateTime.now(),
      createdBy: existing == null ? currentUserId : existing.createdBy,
      updatedAt: DateTime.now(),
    );

    final saved = existing == null
        ? await ref.read(groupProvider.notifier).addExpense(expense)
        : await ref.read(groupProvider.notifier).updateExpense(expense);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      final message = ref.read(groupProvider).errorMessage;
      if (message != null) _showError(message);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Food':
        return Icons.fastfood_rounded;
      case 'Travel':
        return Icons.flight_rounded;
      case 'Bills':
        return Icons.receipt_long_rounded;
      case 'Shopping':
        return Icons.shopping_bag_rounded;
      case 'Entertainment':
        return Icons.movie_rounded;
      case 'Hotel':
        return Icons.hotel_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Food':
        return const Color(0xFFF97316);
      case 'Travel':
        return const Color(0xFF6366F1);
      case 'Bills':
        return const Color(0xFFF43F5E);
      case 'Shopping':
        return const Color(0xFF10B981);
      case 'Entertainment':
        return const Color(0xFFA855F7);
      case 'Hotel':
        return const Color(0xFF0EA5E9);
      default:
        return const Color(0xFF6B7280);
    }
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        text,
        style: GoogleFonts.spaceGrotesk(
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: const Color(0xFF374151),
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupState = ref.watch(groupProvider);
    final members = groupState.members;

    if (members.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFFFAFAFA),
        appBar: AppBar(
          title: Text(
            widget.expense == null ? 'Add Expense' : 'Edit Expense',
            style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w800),
          ),
        ),
        body: const Center(child: Text('No members in group')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE5E7EB), height: 1),
        ),
        iconTheme: const IconThemeData(color: charcoal),
        title: Text(
          widget.expense == null ? 'Add Expense' : 'Edit Expense',
          style: GoogleFonts.spaceGrotesk(
            fontWeight: FontWeight.w800,
            color: charcoal,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: TextButton(
              onPressed: groupState.isMutating ? null : _saveExpense,
              style: TextButton.styleFrom(
                backgroundColor: orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
              ),
              child: Text(
                groupState.isMutating ? 'Saving…' : 'Save',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Description & Amount
            _card(
              child: Column(
                children: [
                  TextField(
                    controller: _descriptionController,
                    style: GoogleFonts.spaceGrotesk(
                      color: charcoal,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Description (e.g. Dinner)',
                      labelStyle: GoogleFonts.spaceGrotesk(
                        color: Colors.grey[500],
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      filled: false,
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFE5E7EB)),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: orange, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: GoogleFonts.spaceGrotesk(
                      color: charcoal,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Total Amount',
                      labelStyle: GoogleFonts.spaceGrotesk(
                        color: Colors.grey[500],
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      filled: false,
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Color(0xFFE5E7EB)),
                      ),
                      focusedBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: orange, width: 2),
                      ),
                      prefixText: '₹ ',
                      prefixStyle: GoogleFonts.spaceGrotesk(
                        color: orange,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Category Selector
            _sectionLabel('Category'),
            SizedBox(
              height: 88,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final isSelected = _selectedCategory == cat;
                  final catColor = _getCategoryColor(cat);
                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = cat),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? catColor : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? catColor
                              : const Color(0xFFE5E7EB),
                          width: isSelected ? 2 : 1,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: catColor.withAlpha(60),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : [],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _getCategoryIcon(cat),
                            color: isSelected ? Colors.white : catColor,
                            size: 22,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            cat,
                            style: GoogleFonts.spaceGrotesk(
                              color: isSelected ? Colors.white : charcoal,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),

            // Paid By Dropdown
            _sectionLabel('Paid By'),
            _card(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: DropdownButtonFormField<String>(
                initialValue: _selectedPayerId,
                dropdownColor: Colors.white,
                style: GoogleFonts.spaceGrotesk(
                  color: charcoal,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
                icon: const Icon(Icons.expand_more_rounded, color: orange),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  prefixIcon: const Icon(
                    Icons.person_rounded,
                    color: orange,
                    size: 20,
                  ),
                  labelText: 'Select Payer',
                  labelStyle: GoogleFonts.spaceGrotesk(
                    color: Colors.grey[500],
                    fontSize: 13,
                  ),
                ),
                items: members.map((m) {
                  return DropdownMenuItem(
                    value: m.id,
                    child: Text(
                      m.name,
                      style: GoogleFonts.spaceGrotesk(
                        color: charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (val) => setState(() => _selectedPayerId = val),
              ),
            ),
            const SizedBox(height: 20),

            // Split Mode Toggle
            _card(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Split Mode',
                    style: GoogleFonts.spaceGrotesk(
                      color: charcoal,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        'Equal',
                        style: GoogleFonts.spaceGrotesk(
                          color: _isEqualSplit ? orange : Colors.grey[400],
                          fontWeight: _isEqualSplit
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                      Switch(
                        value: !_isEqualSplit,
                        activeThumbColor: orange,
                        inactiveThumbColor: orange,
                        activeTrackColor: orange.withAlpha(80),
                        inactiveTrackColor: orange.withAlpha(50),
                        onChanged: (val) =>
                            setState(() => _isEqualSplit = !val),
                      ),
                      Text(
                        'Custom',
                        style: GoogleFonts.spaceGrotesk(
                          color: !_isEqualSplit ? orange : Colors.grey[400],
                          fontWeight: !_isEqualSplit
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Split With
            _sectionLabel(
              _isEqualSplit ? 'Split With (Equal)' : 'Custom Amounts',
            ),
            _card(
              padding: EdgeInsets.zero,
              child: _isEqualSplit
                  ? Column(
                      children: members.map((m) {
                        final isChecked = _selectedMembersForEqualSplit
                            .contains(m.id);
                        return Material(
                          color: Colors.white,
                          child: CheckboxListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 2,
                            ),
                            title: Text(
                              m.name,
                              style: GoogleFonts.spaceGrotesk(
                                color: charcoal,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            value: isChecked,
                            activeColor: orange,
                            checkColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedMembersForEqualSplit.add(m.id);
                                } else {
                                  _selectedMembersForEqualSplit.remove(m.id);
                                }
                              });
                            },
                          ),
                        );
                      }).toList(),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: members.map((m) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: orange.withAlpha(25),
                                  child: Text(
                                    m.name[0].toUpperCase(),
                                    style: GoogleFonts.spaceGrotesk(
                                      color: orange,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    m.name,
                                    style: GoogleFonts.spaceGrotesk(
                                      color: charcoal,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: _customAmountControllers[m.id],
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    style: GoogleFonts.spaceGrotesk(
                                      color: charcoal,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                    decoration: InputDecoration(
                                      prefixText: '₹ ',
                                      prefixStyle: GoogleFonts.spaceGrotesk(
                                        color: orange,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      isDense: true,
                                      labelText: 'Amount',
                                      labelStyle: GoogleFonts.spaceGrotesk(
                                        color: Colors.grey[400],
                                        fontSize: 12,
                                      ),
                                      enabledBorder: const UnderlineInputBorder(
                                        borderSide: BorderSide(
                                          color: Color(0xFFE5E7EB),
                                        ),
                                      ),
                                      focusedBorder: const UnderlineInputBorder(
                                        borderSide: BorderSide(
                                          color: orange,
                                          width: 2,
                                        ),
                                      ),
                                      filled: false,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
            ),
            const SizedBox(height: 32),

            // Save Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: groupState.isMutating ? null : _saveExpense,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  widget.expense == null
                      ? 'Save Expense →'
                      : 'Update Expense →',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
