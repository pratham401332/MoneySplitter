import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/group_provider.dart';
import '../services/auth_service.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static const _orange = Color(0xFFF97316);
  static const _charcoal = Color(0xFF0F172A);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _upiController = TextEditingController();

  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _statusBanner;
  bool _isLinkingNotice = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _upiController.dispose();
    super.dispose();
  }

  Future<void> _submitEmailAuth() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _statusBanner = null;
      _isLinkingNotice = false;
    });

    final authService = ref.read(authServiceProvider);
    final AuthResult result = _isRegisterMode
        ? await authService.registerWithEmailAndPassword(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
            upiId: _upiController.text,
          )
        : await authService.signInWithEmailAndPassword(
            email: _emailController.text,
            password: _passwordController.text,
          );

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (!result.isSuccess && result.message != null) {
        _statusBanner = result.message;
        _isLinkingNotice = result.status == AuthResultStatus.needsLinking;
      }
    });
  }

  Future<void> _signInWithGoogle() async {
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _statusBanner = null;
      _isLinkingNotice = false;
    });

    final result = await ref.read(authServiceProvider).signInWithGoogle();

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (result.status == AuthResultStatus.needsLinking) {
        _isRegisterMode = false;
        _statusBanner = result.message;
        _isLinkingNotice = true;
      } else if (result.status == AuthResultStatus.failure &&
          result.message != null) {
        _statusBanner = result.message;
      }
    });
  }

  void _toggleMode() {
    if (_isSubmitting) return;
    setState(() {
      _isRegisterMode = !_isRegisterMode;
      _statusBanner = null;
      _isLinkingNotice = false;
    });
  }

  @override
  Widget build(BuildContext context) {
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE5E7EB), height: 1),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isRegisterMode ? 'Create Account' : 'Welcome Back',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: _charcoal,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isRegisterMode
                      ? 'Register to split expenses and settle up in real time.'
                      : 'Sign in to access your shared expense groups.',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 20),
                if (_statusBanner != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _isLinkingNotice
                          ? const Color(0xFFFFF7ED)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isLinkingNotice
                            ? _orange.withAlpha(120)
                            : const Color(0xFFFCA5A5),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _isLinkingNotice
                              ? Icons.link_rounded
                              : Icons.error_outline_rounded,
                          color: _isLinkingNotice
                              ? _orange
                              : const Color(0xFFDC2626),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _statusBanner!,
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _charcoal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_isRegisterMode) ...[
                          TextFormField(
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            enabled: !_isSubmitting,
                            style: GoogleFonts.spaceGrotesk(
                              color: _charcoal,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Full Name',
                              prefixIcon: Icon(Icons.person_outline_rounded,
                                  color: _orange),
                            ),
                            validator: (value) {
                              if (_isRegisterMode &&
                                  (value == null || value.trim().isEmpty)) {
                                return 'Please enter your name';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                        ],
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          enabled: !_isSubmitting,
                          style: GoogleFonts.spaceGrotesk(
                            color: _charcoal,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Email Address',
                            prefixIcon:
                                Icon(Icons.email_outlined, color: _orange),
                          ),
                          validator: (value) {
                            final trimmed = value?.trim() ?? '';
                            if (trimmed.isEmpty || !trimmed.contains('@')) {
                              return 'Please enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: _isRegisterMode
                              ? TextInputAction.next
                              : TextInputAction.done,
                          enabled: !_isSubmitting,
                          onFieldSubmitted: (_) {
                            if (!_isRegisterMode) _submitEmailAuth();
                          },
                          style: GoogleFonts.spaceGrotesk(
                            color: _charcoal,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded,
                                color: _orange),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: Colors.grey[500],
                              ),
                              onPressed: () {
                                setState(
                                    () => _obscurePassword = !_obscurePassword);
                              },
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your password';
                            }
                            if (_isRegisterMode && value.length < 6) {
                              return 'Password must be at least 6 characters';
                            }
                            return null;
                          },
                        ),
                        if (_isRegisterMode) ...[
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _upiController,
                            textInputAction: TextInputAction.done,
                            enabled: !_isSubmitting,
                            onFieldSubmitted: (_) => _submitEmailAuth(),
                            style: GoogleFonts.spaceGrotesk(
                              color: _charcoal,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'UPI ID (Optional)',
                              prefixIcon: Icon(
                                  Icons.account_balance_wallet_outlined,
                                  color: _orange),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _isSubmitting ? null : _submitEmailAuth,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _charcoal,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isRegisterMode
                                      ? 'Create Account →'
                                      : 'Sign In →',
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'OR',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey[500],
                        ),
                      ),
                    ),
                    const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _signInWithGoogle,
                  icon: const Icon(Icons.g_mobiledata_rounded,
                      color: _orange, size: 28),
                  label: Text(
                    'Continue with Google',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _charcoal,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _charcoal,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Color(0xFFE5E7EB), width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: _isSubmitting ? null : _toggleMode,
                  child: Text(
                    _isRegisterMode
                        ? 'Already have an account? Sign In'
                        : 'New to MoneySplitter? Create Account',
                    style: GoogleFonts.spaceGrotesk(
                      color: _orange,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens a bottom sheet displaying the authenticated user's profile, UPI ID,
/// provider linking options, and sign-out action.
Future<void> showAccountSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _AccountSheet(),
  );
}

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet();

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  static const _orange = Color(0xFFF97316);
  static const _charcoal = Color(0xFF0F172A);

  final _upiController = TextEditingController();
  bool _initializedUpi = false;
  bool _busy = false;
  String? _feedback;
  bool _isError = false;

  @override
  void dispose() {
    _upiController.dispose();
    super.dispose();
  }

  Future<void> _saveUpi() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      await ref.read(authServiceProvider).updateUpiId(_upiController.text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _isError = false;
        _feedback = 'UPI ID updated.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _isError = true;
        _feedback = 'Could not update UPI ID right now.';
      });
    }
  }

  Future<void> _linkGoogle() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final result = await ref.read(authServiceProvider).linkGoogleAccount();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result.isSuccess) {
        _isError = false;
        _feedback = result.message ?? 'Google account linked.';
      } else if (result.status != AuthResultStatus.cancelled) {
        _isError = true;
        _feedback = result.message;
      }
    });
  }

  Future<void> _promptLinkEmailPassword(String currentEmail) async {
    final emailCtrl = TextEditingController(text: currentEmail);
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Link Email & Password',
          style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w800),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email Address'),
                validator: (v) =>
                    (v == null || !v.contains('@')) ? 'Valid email required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password'),
                validator: (v) =>
                    (v == null || v.length < 6) ? 'At least 6 characters' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Link'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() {
        _busy = true;
        _feedback = null;
      });
      final result = await ref.read(authServiceProvider).linkEmailAndPassword(
            email: emailCtrl.text,
            password: passCtrl.text,
          );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _isError = !result.isSuccess;
        _feedback = result.message;
      });
    }

    emailCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref.read(authServiceProvider).signOut();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authStateProvider).asData?.value;
    final profile = ref.watch(currentUserProfileProvider).asData?.value;
    final authService = ref.watch(authServiceProvider);

    if (!_initializedUpi && profile != null) {
      _upiController.text = profile.upiId ?? '';
      _initializedUpi = true;
    }

    final displayName = profile?.name ?? session?.displayName ?? 'User';
    final email = profile?.email ?? session?.email ?? '';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: _orange.withAlpha(30),
                child: Text(
                  displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U',
                  style: GoogleFonts.spaceGrotesk(
                    color: _orange,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _charcoal,
                      ),
                    ),
                    Text(
                      email,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 13,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_feedback != null) ...[
            Text(
              _feedback!,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _upiController,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Your UPI ID',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _busy ? null : _saveUpi,
                child: const Text('Save'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (session != null && !session.hasGoogleProvider) ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : _linkGoogle,
              icon: const Icon(Icons.link_rounded, color: _orange),
              label: Text(
                authService.hasPendingCredentialLink
                    ? 'Confirm Linking Google Account'
                    : 'Link Google Account',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w700,
                  color: _charcoal,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (session != null && !session.hasPasswordProvider) ...[
            OutlinedButton.icon(
              onPressed:
                  _busy ? null : () => _promptLinkEmailPassword(email),
              icon: const Icon(Icons.password_rounded, color: _orange),
              label: Text(
                'Link Email & Password',
                style: GoogleFonts.spaceGrotesk(
                  fontWeight: FontWeight.w700,
                  color: _charcoal,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          ElevatedButton.icon(
            onPressed: _busy ? null : _signOut,
            style: ElevatedButton.styleFrom(
              backgroundColor: _charcoal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.logout_rounded),
            label: Text(
              'Sign Out',
              style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
