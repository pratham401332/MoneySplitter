import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/expense_models.dart';
import '../providers/group_provider.dart';
import 'auth_screen.dart';
import 'group_dashboard_screen.dart';

class GroupSetupScreen extends ConsumerStatefulWidget {
  const GroupSetupScreen({super.key});

  @override
  ConsumerState<GroupSetupScreen> createState() => _GroupSetupScreenState();
}

class _GroupSetupScreenState extends ConsumerState<GroupSetupScreen> {
  static const _orange = Color(0xFFF97316);
  static const _charcoal = Color(0xFF0F172A);

  final _groupNameController = TextEditingController();
  final _inviteInputController = TextEditingController();
  bool _isJoinMode = false;

  @override
  void dispose() {
    _groupNameController.dispose();
    _inviteInputController.dispose();
    super.dispose();
  }

  Future<void> _createGroup() async {
    final name = _groupNameController.text.trim();
    if (name.isEmpty) {
      _showSnack('Please enter a group name');
      return;
    }

    final created = await ref.read(groupProvider.notifier).createGroup(name);
    if (!mounted) return;

    if (created != null) {
      _groupNameController.clear();
      _openGroup(created);
    } else {
      final err = ref.read(groupProvider).errorMessage;
      if (err != null) _showSnack(err);
    }
  }

  Future<void> _joinGroup([String? explicitToken]) async {
    final input = explicitToken ?? _inviteInputController.text.trim();
    if (input.isEmpty) {
      _showSnack('Please enter an invite code or invite link');
      return;
    }

    final joined = await ref.read(groupProvider.notifier).joinGroup(input);
    if (!mounted) return;

    if (joined != null) {
      _inviteInputController.clear();
      _openGroup(joined);
    } else {
      final err = ref.read(groupProvider).errorMessage;
      if (err != null) _showSnack(err);
    }
  }

  void _openGroup(GroupModel group) {
    ref.read(groupProvider.notifier).selectGroup(group.id);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const GroupDashboardScreen()),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupState = ref.watch(groupProvider);
    final currentUid = ref.watch(authStateProvider).asData?.value?.uid;
    final pendingToken = groupState.pendingInviteToken;

    if (pendingToken != null && _inviteInputController.text.isEmpty) {
      _inviteInputController.text = pendingToken;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: Text(
          'MoneySplitter',
          style: GoogleFonts.spaceGrotesk(
            fontWeight: FontWeight.w800,
            color: _charcoal,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_outlined, color: _orange),
            onPressed: () => showAccountSheet(context),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE5E7EB), height: 1),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your Groups',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _charcoal,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Create a shared group or join one with a secure invite.',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 16),

            if (pendingToken != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _orange.withAlpha(120)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link_rounded, color: _orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Invite Link Detected',
                            style: GoogleFonts.spaceGrotesk(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: _charcoal,
                            ),
                          ),
                          Text(
                            'Code: $pendingToken',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 12,
                              color: Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: groupState.isMutating
                          ? null
                          : () => ref
                              .read(groupProvider.notifier)
                              .setPendingInviteToken(null),
                      child: const Text('Dismiss'),
                    ),
                    ElevatedButton(
                      onPressed: groupState.isMutating
                          ? null
                          : () => _joinGroup(pendingToken),
                      child: const Text('Join'),
                    ),
                  ],
                ),
              ),
            ],

            // Mode switcher + Create / Join Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _ModeTab(
                          label: 'Create Group',
                          selected: !_isJoinMode,
                          onTap: () => setState(() => _isJoinMode = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ModeTab(
                          label: 'Join via Invite',
                          selected: _isJoinMode,
                          onTap: () => setState(() => _isJoinMode = true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (!_isJoinMode) ...[
                    TextFormField(
                      controller: _groupNameController,
                      enabled: !groupState.isMutating,
                      style: GoogleFonts.spaceGrotesk(
                        color: _charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Group Name',
                        prefixIcon:
                            const Icon(Icons.group_rounded, color: _orange),
                        labelStyle:
                            GoogleFonts.spaceGrotesk(color: Colors.grey[600]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: groupState.isMutating ? null : _createGroup,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _charcoal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: groupState.isMutating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Create & Open Group →',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ] else ...[
                    TextFormField(
                      controller: _inviteInputController,
                      enabled: !groupState.isMutating,
                      style: GoogleFonts.spaceGrotesk(
                        color: _charcoal,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Invite Code or Link',
                        hintText: 'e.g. ABCD1234EFGH or moneysplitter://join?...',
                        prefixIcon: const Icon(
                          Icons.vpn_key_outlined,
                          color: _orange,
                        ),
                        labelStyle:
                            GoogleFonts.spaceGrotesk(color: Colors.grey[600]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: groupState.isMutating ? null : _joinGroup,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _orange,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: groupState.isMutating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Join Group →',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),
            Text(
              'Active Groups (${groupState.userGroups.length})',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _charcoal,
              ),
            ),
            const SizedBox(height: 10),

            Expanded(
              child: groupState.isLoadingGroups && groupState.userGroups.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(color: _orange),
                    )
                  : groupState.userGroups.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.groups_outlined,
                                size: 48,
                                color: Colors.grey[300],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'No groups yet',
                                style: GoogleFonts.spaceGrotesk(
                                  color: Colors.grey[500],
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Create a new group or join via an invite link.',
                                style: GoogleFonts.spaceGrotesk(
                                  color: Colors.grey[400],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: groupState.userGroups.length,
                          itemBuilder: (context, index) {
                            final group = groupState.userGroups[index];
                            final isCreator =
                                currentUid != null && group.createdBy == currentUid;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Material(
                                color: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: const BorderSide(
                                    color: Color(0xFFE5E7EB),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                  onTap: () => _openGroup(group),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 6,
                                  ),
                                  leading: CircleAvatar(
                                    backgroundColor: _orange.withAlpha(30),
                                    child: Text(
                                      group.name.isNotEmpty
                                          ? group.name[0].toUpperCase()
                                          : 'G',
                                      style: GoogleFonts.spaceGrotesk(
                                        color: _orange,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    group.name,
                                    style: GoogleFonts.spaceGrotesk(
                                      color: _charcoal,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${group.members.length} member${group.members.length == 1 ? '' : 's'}${isCreator ? ' • Creator' : ''}',
                                    style: GoogleFonts.spaceGrotesk(
                                      color: Colors.grey[500],
                                      fontSize: 12,
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    color: _orange,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const charcoal = Color(0xFF0F172A);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? charcoal : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            color: selected ? Colors.white : charcoal,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
