import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../providers/document_auth_provider.dart';
import '../../widgets/dialogs/change_password_dialog.dart';

class DocumentSectionLoginScreen extends ConsumerStatefulWidget {
  final VoidCallback? onLoginSuccess;

  const DocumentSectionLoginScreen({
    super.key,
    this.onLoginSuccess,
  });

  @override
  ConsumerState<DocumentSectionLoginScreen> createState() =>
      _DocumentSectionLoginScreenState();
}

class _DocumentSectionLoginScreenState
    extends ConsumerState<DocumentSectionLoginScreen> {
  final _userIdController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _isResetDialogOpen = false;

  @override
  void dispose() {
    _userIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleCtrlPReset() async {
    if (_isResetDialogOpen || !mounted) return;
    _isResetDialogOpen = true;
    try {
      await ChangePasswordDialog.show(
        context,
        title: 'Reset Password',
        submitButtonText: 'Reset Password',
      );
    } finally {
      if (mounted) {
        _isResetDialogOpen = false;
      }
    }
  }

  Future<void> _handleLogin() async {
    final userId = _userIdController.text.trim();
    final password = _passwordController.text;

    if (userId.isEmpty || password.isEmpty) {
      ref.read(documentAuthProvider.notifier).login(userId, password);
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final success = await ref
        .read(documentAuthProvider.notifier)
        .login(userId, password);

    if (mounted) {
      setState(() {
        _isSubmitting = false;
      });
      if (success && widget.onLoginSuccess != null) {
        widget.onLoginSuccess!();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(documentAuthProvider);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): _handleCtrlPReset,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFFEBF3FA),
      body: Stack(
        children: [
          // ─── 1. Background Visual Atmosphere ─────────────────────────────
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFE2EDF7),
                    Color(0xFFEFF5FA),
                    Color(0xFFF6FAFE),
                  ],
                ),
              ),
            ),
          ),

          // ─── 2. Left Background: Document Stack & Handwriting ─────────────
          Positioned(
            left: 20,
            bottom: 40,
            child: Opacity(
              opacity: 0.85,
              child: SizedBox(
                width: 320,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Stack Binder / Folder visual representation
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCategoryLabel('DOCUMENTS', isPrimary: true),
                          const SizedBox(height: 14),
                          _buildCategoryLabel('COMPLIANCE'),
                          const SizedBox(height: 14),
                          _buildCategoryLabel('CERTIFICATES'),
                          const SizedBox(height: 14),
                          _buildCategoryLabel('REPORTS'),
                          const SizedBox(height: 14),
                          _buildCategoryLabel('INVOICES'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 36),

                    // Cursive Text "Secure Organize Stay Compliant"
                    Padding(
                      padding: const EdgeInsets.only(left: 12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Secure',
                            style: GoogleFonts.caveat(
                              fontSize: 40,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                              height: 0.9,
                            ),
                          ),
                          Text(
                            'Organize',
                            style: GoogleFonts.caveat(
                              fontSize: 40,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                              height: 0.9,
                            ),
                          ),
                          Text(
                            'Stay Compliant',
                            style: GoogleFonts.caveat(
                              fontSize: 40,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                              height: 0.9,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 160,
                            height: 2,
                            color: const Color(0xFF94A3B8).withValues(alpha: 0.6),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ─── 3. Right Background: Translucent Document Lock Graphic ──────
          Positioned(
            right: 40,
            top: MediaQuery.of(context).size.height * 0.22,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.25,
                child: SizedBox(
                  width: 260,
                  height: 340,
                  child: Stack(
                    children: [
                      // Document sheet outline
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.3),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(20),
                            bottomLeft: Radius.circular(20),
                            bottomRight: Radius.circular(20),
                            topRight: Radius.circular(60),
                          ),
                          border: Border.all(
                            color: const Color(0xFF3B82F6),
                            width: 3,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(28.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (int i = 0; i < 5; i++) ...[
                                Container(
                                  width: i % 2 == 0 ? 140 : 100,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF3B82F6).withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ]
                            ],
                          ),
                        ),
                      ),

                      // Floating translucent lock badge
                      Positioned(
                        right: 10,
                        bottom: 20,
                        child: Container(
                          width: 100,
                          height: 120,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFF3B82F6),
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF3B82F6).withValues(alpha: 0.15),
                                blurRadius: 16,
                              )
                            ],
                          ),
                          child: const Icon(
                            Icons.lock_rounded,
                            size: 54,
                            color: Color(0xFF2563EB),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ─── 4. Centered White Login Card ────────────────────────────────
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                width: 440,
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 38,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 30,
                      spreadRadius: 4,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Document & Lock Badge Icon
                    _buildTopHeaderIcon(),
                    const SizedBox(height: 20),

                    // Heading
                    Text(
                      'Document Section',
                      style: GoogleFonts.inter(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Subtitle
                    Text(
                      'Please enter your credentials to access\nthe Document Section',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: const Color(0xFF64748B),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Form Fields
                    // User ID Label
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'User ID',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // User ID Input
                    TextField(
                      controller: _userIdController,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => ref.read(documentAuthProvider.notifier).clearError(),
                      decoration: InputDecoration(
                        hintText: 'Enter your User ID',
                        hintStyle: GoogleFonts.inter(
                          color: const Color(0xFF94A3B8),
                          fontSize: 14,
                        ),
                        prefixIcon: const Icon(
                          Icons.person_outline_rounded,
                          color: Color(0xFF64748B),
                          size: 20,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        fillColor: Colors.white,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF2563EB),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Password Label
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Password',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Password Input
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _handleLogin(),
                      onChanged: (_) => ref.read(documentAuthProvider.notifier).clearError(),
                      decoration: InputDecoration(
                        hintText: 'Enter your password',
                        hintStyle: GoogleFonts.inter(
                          color: const Color(0xFF94A3B8),
                          fontSize: 14,
                        ),
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                          color: Color(0xFF64748B),
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: const Color(0xFF64748B),
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        fillColor: Colors.white,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF2563EB),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Large Blue Login Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _handleLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1D6FDC),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Login',
                                style: GoogleFonts.inter(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.2,
                                ),
                              ),
                      ),
                    ),

                    // Invalid Credentials Error Message
                    if (authState.errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        authState.errorMessage!,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFFDC2626),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // ─── 6. Bottom Right Joshi Scale Branding ─────────────────────────
          Positioned(
            right: 36,
            bottom: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'JOSHI SCALE',
                      style: GoogleFonts.inter(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF0F4C81),
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      '®',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F4C81),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                // Red underline beneath JOSHI part
                Container(
                  width: 140,
                  height: 3,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'WEIGHING TRUST SINCE 1960',
                  style: GoogleFonts.inter(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  ),
);
  }

  Widget _buildCategoryLabel(String title, {bool isPrimary = false}) {
    return Text(
      title,
      style: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: isPrimary
            ? const Color(0xFF3B82F6)
            : const Color(0xFF64748B).withValues(alpha: 0.7),
        letterSpacing: 1.5,
      ),
    );
  }

  Widget _buildTopHeaderIcon() {
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        children: [
          // Document Page Base Icon
          Center(
            child: Container(
              width: 58,
              height: 68,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF64748B).withValues(alpha: 0.4),
                  width: 2,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < 4; i++) ...[
                      Container(
                        width: i == 3 ? 18 : 34,
                        height: 3,
                        decoration: BoxDecoration(
                          color: const Color(0xFF94A3B8),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      if (i < 3) const SizedBox(height: 5),
                    ]
                  ],
                ),
              ),
            ),
          ),

          // Overlapping Blue Lock Circle Badge
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFF1D6FDC),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white,
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF1D6FDC).withValues(alpha: 0.3),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.lock_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
