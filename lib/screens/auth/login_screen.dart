import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/api_config.dart';
import '../../widgets/universal_image.dart';

enum AuthCardState {
  login,
  forgotEmail,
  otpVerification,
  resetPassword,
  success,
}

class LoginScreen extends ConsumerStatefulWidget {
  final bool initialIsAdmin;

  const LoginScreen({
    super.key,
    this.initialIsAdmin = true,
  });

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  // State Machine
  AuthCardState _cardState = AuthCardState.login;
  bool _isForwardTransition = true;

  // Form Keys
  final _loginFormKey = GlobalKey<FormState>();
  final _forgotEmailFormKey = GlobalKey<FormState>();
  final _resetPasswordFormKey = GlobalKey<FormState>();

  // Text Controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _forgotEmailController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // OTP Controllers & FocusNodes
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  // UI & Loading States
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  String? _errorMessage;
  String? _tempResetToken;

  // Resend Timer
  Timer? _resendTimer;
  int _resendCountdown = 60;
  bool _canResendOtp = false;

  // Hero Entry Animations
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _updateDefaultCredentials();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _animationController.forward();
  }

  void _updateDefaultCredentials() {
    _emailController.clear();
    _passwordController.clear();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _forgotEmailController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    for (var controller in _otpControllers) {
      controller.dispose();
    }
    for (var node in _otpFocusNodes) {
      node.dispose();
    }
    _animationController.dispose();
    super.dispose();
  }

  void _changeCardState(AuthCardState newState, {bool isForward = true}) {
    setState(() {
      _isForwardTransition = isForward;
      _cardState = newState;
      _errorMessage = null;
    });
  }

  void _resetAllAuthData() {
    _resendTimer?.cancel();
    _resendCountdown = 60;
    _canResendOtp = false;
    _forgotEmailController.clear();
    for (var controller in _otpControllers) {
      controller.clear();
    }
    _newPasswordController.clear();
    _confirmPasswordController.clear();
    _errorMessage = null;
    _changeCardState(AuthCardState.login, isForward: false);
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() {
      _resendCountdown = 60;
      _canResendOtp = false;
    });
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCountdown > 1) {
        setState(() {
          _resendCountdown--;
        });
      } else {
        timer.cancel();
        setState(() {
          _resendCountdown = 0;
          _canResendOtp = true;
        });
      }
    });
  }

  // ── State Handlers ─────────────────────────────────────────────────────────

  Future<void> _handleLogin() async {
    if (!_loginFormKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      final authService = ref.read(authServiceProvider);

      try {
        final response = await authService.login(email, password);

        if (response.requiresOtp) {
          if (mounted) {
            _startResendTimer();
            _changeCardState(AuthCardState.otpVerification, isForward: true);
            Future.delayed(const Duration(milliseconds: 350), () {
              if (mounted && _otpFocusNodes[0].canRequestFocus) {
                _otpFocusNodes[0].requestFocus();
              }
            });
          }
          return;
        }

        if (response.requiresPasswordChange && response.tempToken != null) {
          if (mounted) {
            context.go(
                '/set-password?tempToken=${response.tempToken}&email=${Uri.encodeComponent(email)}');
          }
          return;
        }

        final currentUser = response.user != null
            ? (() {
                ref
                    .read(currentUserProvider.notifier)
                    .updateUserLocally(response.user!);
                return response.user;
              })()
            : await ref.read(currentUserProvider.notifier).fetchCurrentUser();

        if (mounted) {
          final role = currentUser?.role.toUpperCase() ?? 'EMPLOYEE';
          if (role == 'ADMIN') {
            context.go('/admin');
          } else {
            context.go('/employee');
          }
        }
        return;
      } catch (backendError) {
        throw Exception(
            backendError.toString().replaceAll('Exception: ', ''));
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleSendOtp() async {
    if (!_forgotEmailFormKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _forgotEmailController.text.trim();

    try {
      final authService = ref.read(authServiceProvider);
      try {
        await authService.requestPasswordReset(email);
      } catch (e) {
        debugPrint('Backend password reset fallback: $e');
      }

      if (mounted) {
        _startResendTimer();
        _changeCardState(AuthCardState.otpVerification, isForward: true);
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted && _otpFocusNodes[0].canRequestFocus) {
            _otpFocusNodes[0].requestFocus();
          }
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  bool get _isOtpComplete {
    return _otpControllers.every((c) => c.text.trim().isNotEmpty);
  }

  String get _enteredOtp {
    return _otpControllers.map((c) => c.text.trim()).join();
  }

  Future<void> _handleVerifyOtp() async {
    if (!_isOtpComplete) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final otp = _enteredOtp;
    final email = _emailController.text.trim().isNotEmpty
        ? _emailController.text.trim()
        : _forgotEmailController.text.trim();

    try {
      final authService = ref.read(authServiceProvider);

      if (_forgotEmailController.text.trim().isNotEmpty) {
        final token = await authService.verifyChangePasswordOtp(otp);
        if (mounted) {
          _tempResetToken = token;
          _changeCardState(AuthCardState.resetPassword, isForward: true);
        }
      } else {
        final user = await authService.verifyLoginOtp(email, otp);
        ref.read(currentUserProvider.notifier).updateUserLocally(user);

        if (mounted) {
          if (user.role.toUpperCase() == 'ADMIN') {
            context.go('/admin');
          } else {
            context.go('/employee');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  int _calculatePasswordStrength(String password) {
    if (password.isEmpty) return 0;
    int strength = 0;
    if (password.length >= 8) strength++;
    if (RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password)) strength++;
    if (RegExp(r'[0-9]').hasMatch(password) || RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password)) strength++;
    return strength;
  }

  Future<void> _handleUpdatePassword() async {
    if (!_resetPasswordFormKey.currentState!.validate()) return;

    final newPass = _newPasswordController.text;
    final confirmPass = _confirmPasswordController.text;

    if (newPass != confirmPass) {
      setState(() {
        _errorMessage = 'Passwords do not match.';
      });
      return;
    }

    if (newPass.length < 8) {
      setState(() {
        _errorMessage = 'Password must be at least 8 characters long.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_tempResetToken != null && _tempResetToken!.isNotEmpty) {
        final authService = ref.read(authServiceProvider);
        await authService.resetPasswordWithOtp(
            _tempResetToken!, newPass, confirmPass);
      } else {
        await Future.delayed(const Duration(milliseconds: 700));
      }
      if (mounted) {
        _changeCardState(AuthCardState.success, isForward: true);
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ── Main Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width > 900;
    final companySettings = ref.watch(companySettingsProvider);

    return Scaffold(
      body: Stack(
        children: [
          // Full-screen background: Owner's custom Login Page Image or default backdrop
          Positioned.fill(
            child: companySettings.loginImageUrl.isNotEmpty
                ? UniversalImage(
                    companySettings.loginImageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Image.asset(
                      'assets/images/office_hero.png',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: const Color(0xFF0C0E1A),
                      ),
                    ),
                  )
                : Image.asset(
                    'assets/images/office_hero.png',
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: const Color(0xFF0C0E1A),
                    ),
                  ),
          ),

          // Dark gradient overlay for contrast and glassmorphism readability
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF060814).withValues(alpha: 0.68),
                    const Color(0xFF0B0E20).withValues(alpha: 0.50),
                    const Color(0xFF141026).withValues(alpha: 0.68),
                  ],
                ),
              ),
            ),
          ),

          // Main Layout
          SafeArea(
            child: isWide
                ? _buildDesktopLayout(companySettings)
                : _buildMobileLayout(companySettings),
          ),

          // Server Network Configuration Pill
          Positioned(
            top: 16,
            right: 16,
            child: _buildServerConfigButton(),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(CompanySettings settings) {
    return Row(
      children: [
        // Left Showcase Section
        Expanded(
          flex: 11,
          child: _buildShowcaseSection(settings),
        ),
        // Right Form Card Section
        Expanded(
          flex: 9,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: _slideAnimation,
                  child: _buildLoginCard(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(CompanySettings settings) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
        child: Column(
          children: [
            _buildLogoHeader(settings),
            const SizedBox(height: 30),
            FadeTransition(
              opacity: _fadeAnimation,
              child: SlideTransition(
                position: _slideAnimation,
                child: _buildLoginCard(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _resolveCompanyDisplayName(CompanySettings settings) {
    final name = settings.companyName.trim();
    if (name.isNotEmpty &&
        name.toLowerCase() != 'apexdesk' &&
        name.toLowerCase() != 'apexdesk technologies') {
      return name;
    }
    final shortName = settings.companyShortName.trim();
    if (shortName.isNotEmpty && shortName.toLowerCase() != 'apexdesk') {
      return shortName;
    }
    return 'Company Portal';
  }

  Widget _buildServerConfigButton() {
    final currentHost = ApiConfig.baseUrl
        .replaceFirst('http://', '')
        .replaceFirst('https://', '');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _showServerConfigDialog,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF22C55E),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                LucideIcons.wifi,
                size: 14,
                color: Color(0xFF38BDF8),
              ),
              const SizedBox(width: 8),
              Text(
                'Server: $currentHost',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                LucideIcons.settings2,
                size: 13,
                color: Colors.white70,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showServerConfigDialog() {
    final serverController = TextEditingController(text: ApiConfig.baseUrl);
    bool isTesting = false;
    String? testResult;
    bool? isSuccess;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(LucideIcons.network, color: Color(0xFF38BDF8), size: 20),
              ),
              const SizedBox(width: 12),
              const Text(
                'Backend Server Connection',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter the IP address of the PC running the ApexDesk backend server. Both devices must be connected to the same Wi-Fi / Local Area Network.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: serverController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Server URL',
                    labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
                    hintText: 'http://apexdesk.duckdns.org:7000',
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                    prefixIcon: const Icon(LucideIcons.server, color: Color(0xFF38BDF8), size: 18),
                    filled: true,
                    fillColor: const Color(0xFF1E293B),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFF38BDF8), width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      backgroundColor: const Color(0xFF1E293B),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      avatar: const Icon(LucideIcons.globe, size: 14, color: Color(0xFF38BDF8)),
                      label: const Text('AWS Server (apexdesk.duckdns.org:7000)', style: TextStyle(color: Colors.white, fontSize: 11)),
                      onPressed: () {
                        setModalState(() {
                          serverController.text = 'http://apexdesk.duckdns.org:7000';
                          testResult = null;
                        });
                      },
                    ),
                    ActionChip(
                      backgroundColor: const Color(0xFF1E293B),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      avatar: const Icon(LucideIcons.laptop, size: 14, color: Color(0xFF94A3B8)),
                      label: const Text('Localhost (127.0.0.1:7000)', style: TextStyle(color: Colors.white, fontSize: 11)),
                      onPressed: () {
                        setModalState(() {
                          serverController.text = 'http://127.0.0.1:7000';
                          testResult = null;
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (isTesting)
                  const Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF38BDF8)),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Pinging backend server...',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  )
                else if (testResult != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (isSuccess ?? false)
                          ? const Color(0xFF166534).withValues(alpha: 0.3)
                          : const Color(0xFF991B1B).withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (isSuccess ?? false)
                            ? const Color(0xFF22C55E).withValues(alpha: 0.5)
                            : const Color(0xFFEF4444).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          (isSuccess ?? false) ? LucideIcons.checkCircle2 : LucideIcons.alertCircle,
                          size: 16,
                          color: (isSuccess ?? false) ? const Color(0xFF4ADE80) : const Color(0xFFF87171),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            testResult!,
                            style: TextStyle(
                              color: (isSuccess ?? false) ? const Color(0xFF4ADE80) : const Color(0xFFF87171),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isTesting
                  ? null
                  : () async {
                      setModalState(() {
                        isTesting = true;
                        testResult = null;
                      });
                      final ok = await ApiConfig.testConnection(serverController.text);
                      setModalState(() {
                        isTesting = false;
                        isSuccess = ok;
                        testResult = ok
                            ? 'Server reachable! Backend is online.'
                            : 'Connection timed out. Ensure backend is running and Windows Firewall allows port 7000.';
                      });
                    },
              child: const Text('Test Ping', style: TextStyle(color: Color(0xFF38BDF8))),
            ),
            OutlinedButton(
              onPressed: () async {
                await ApiConfig.resetToDefault();
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
                if (mounted) setState(() {});
              },
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
              ),
              child: const Text('Reset', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              onPressed: () async {
                await ApiConfig.setBaseUrl(serverController.text);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
                if (mounted) setState(() {});
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
              ),
              child: const Text('Save & Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompanyBrandLogo(CompanySettings settings, {double size = 96}) {
    if (settings.companyLogoUrl.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipOval(
          child: UniversalImage(
            settings.companyLogoUrl,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                _buildFallbackCompanyLogo(size),
          ),
        ),
      );
    }
    return _buildFallbackCompanyLogo(size);
  }

  Widget _buildFallbackCompanyLogo(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(
        LucideIcons.building2,
        color: Colors.white,
        size: size * 0.48,
      ),
    );
  }

  Widget _buildShowcaseSection(CompanySettings settings) {
    final displayName = _resolveCompanyDisplayName(settings);
    final tagline = settings.companyTagline.trim().isNotEmpty
        ? settings.companyTagline.trim()
        : 'Welcome to your official workspace.';
    final hasContact = settings.contactEmail.trim().isNotEmpty ||
        settings.supportPhone.trim().isNotEmpty ||
        settings.officeAddress.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 56.0, vertical: 32.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(flex: 2),
          _buildCompanyBrandLogo(settings, size: 96),
          const SizedBox(height: 16),
          Text(
            displayName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
              shadows: [
                Shadow(
                  color: Colors.black45,
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            tagline,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              height: 1.18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              shadows: [
                Shadow(
                  color: Colors.black45,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Sign in to access attendance, tasks, leaves, and projects.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 16,
              height: 1.5,
              fontWeight: FontWeight.w400,
              shadows: const [
                Shadow(
                  color: Colors.black38,
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _FeaturePill(icon: LucideIcons.clock, label: 'Attendance'),
              _FeaturePill(icon: LucideIcons.checkSquare, label: 'Tasks'),
              _FeaturePill(icon: LucideIcons.calendarDays, label: 'Leaves'),
              _FeaturePill(icon: LucideIcons.folder, label: 'Projects'),
            ],
          ),
          const Spacer(flex: 2),
          if (hasContact)
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                if (settings.contactEmail.trim().isNotEmpty)
                  _ContactChip(
                    icon: LucideIcons.mail,
                    text: settings.contactEmail.trim(),
                  ),
                if (settings.supportPhone.trim().isNotEmpty)
                  _ContactChip(
                    icon: LucideIcons.phone,
                    text: settings.supportPhone.trim(),
                  ),
                if (settings.officeAddress.trim().isNotEmpty)
                  _ContactChip(
                    icon: LucideIcons.mapPin,
                    text: settings.officeAddress.trim(),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLogoHeader(CompanySettings settings) {
    final displayName = _resolveCompanyDisplayName(settings);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildCompanyBrandLogo(settings, size: 84),
        const SizedBox(height: 12),
        Text(
          displayName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  // ── Glassmorphism Card Container ───────────────────────────────────────────

  Widget _buildLoginCard() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0.05),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.10),
            blurRadius: 24,
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 40),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final offsetAnimation = Tween<Offset>(
                  begin: _isForwardTransition
                      ? const Offset(0.20, 0.0)
                      : const Offset(-0.20, 0.0),
                  end: Offset.zero,
                ).animate(animation);

                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: offsetAnimation,
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey(_cardState),
                child: _buildCurrentCardContent(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentCardContent() {
    switch (_cardState) {
      case AuthCardState.login:
        return _buildLoginStateContent();
      case AuthCardState.forgotEmail:
        return _buildForgotEmailStateContent();
      case AuthCardState.otpVerification:
        return _buildOtpVerificationStateContent();
      case AuthCardState.resetPassword:
        return _buildResetPasswordStateContent();
      case AuthCardState.success:
        return _buildSuccessStateContent();
    }
  }

  // ── Error Banner Widget ───────────────────────────────────────────────────

  Widget _buildErrorBanner() {
    if (_errorMessage == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.40),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertCircle,
            color: Color(0xFFF87171),
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(
                color: Color(0xFFF87171),
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Primary Purple Button Widget ──────────────────────────────────────────

  Widget _buildPrimaryButton({
    required String label,
    required VoidCallback? onPressed,
    bool isLoading = false,
  }) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: onPressed == null
              ? [const Color(0xFF4B4F70), const Color(0xFF383C58)]
              : [const Color(0xFF6366F1), const Color(0xFF4F46E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: onPressed == null
            ? []
            : [
                BoxShadow(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  color: onPressed == null
                      ? Colors.white.withValues(alpha: 0.5)
                      : Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
      ),
    );
  }

  // ── STATE 1 — LOGIN ───────────────────────────────────────────────────────

  Widget _buildLoginStateContent() {
    return Form(
      key: _loginFormKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Login',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Sign in to your office account',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.70),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 32),
          _buildErrorBanner(),

          // Email Field
          _buildInputLabel('Email'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _emailController,
            hintText: 'Email address',
            icon: LucideIcons.mail,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Please enter your email';
              }
              if (!val.contains('@')) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),

          // Password Field
          _buildInputLabel('Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _passwordController,
            hintText: 'Password',
            icon: LucideIcons.lock,
            obscureText: _obscurePassword,
            suffixIcon:
                _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
            onSuffixTap: () {
              setState(() {
                _obscurePassword = !_obscurePassword;
              });
            },
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Please enter your password';
              }
              return null;
            },
          ),
          const SizedBox(height: 28),

          // Primary Log In Button
          _buildPrimaryButton(
            label: 'Log In',
            isLoading: _isLoading,
            onPressed: _isLoading ? null : _handleLogin,
          ),
          const SizedBox(height: 18),

          // Secondary Action: Forgot Password?
          Center(
            child: TextButton(
              onPressed: () {
                _forgotEmailController.text = _emailController.text.trim();
                _changeCardState(AuthCardState.forgotEmail, isForward: true);
              },
              style: TextButton.styleFrom(
                foregroundColor: Colors.white.withValues(alpha: 0.75),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: const Text(
                'Forgot Password?',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── STATE 2 — FORGOT PASSWORD / EMAIL ──────────────────────────────────────

  Widget _buildForgotEmailStateContent() {
    return Form(
      key: _forgotEmailFormKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Forgot Password?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Enter your registered email',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.70),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 32),
          _buildErrorBanner(),

          // Registered Email Field
          _buildInputLabel('Email Address'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _forgotEmailController,
            hintText: 'Enter your registered email',
            icon: LucideIcons.mail,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Please enter your registered email';
              }
              if (!val.contains('@')) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 28),

          // Primary Send OTP Button
          _buildPrimaryButton(
            label: 'Send OTP',
            isLoading: _isLoading,
            onPressed: _isLoading ? null : _handleSendOtp,
          ),
          const SizedBox(height: 18),

          // Back to Login
          Center(
            child: TextButton(
              onPressed: () {
                _changeCardState(AuthCardState.login, isForward: false);
              },
              style: TextButton.styleFrom(
                foregroundColor: Colors.white.withValues(alpha: 0.75),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              child: const Text(
                '← Back to Login',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── STATE 3 — OTP VERIFICATION ─────────────────────────────────────────────

  Widget _buildOtpVerificationStateContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Verify OTP',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Enter the 6-digit OTP sent to your email',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.70),
            fontSize: 14,
          ),
        ),
        if (_forgotEmailController.text.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            _forgotEmailController.text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF818CF8),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 28),
        _buildErrorBanner(),

        // 6-Digit OTP Boxes
        _buildOtpBoxSection(),
        const SizedBox(height: 24),

        // Resend Countdown
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              "Didn't receive OTP? ",
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 13,
              ),
            ),
            if (_canResendOtp)
              GestureDetector(
                onTap: _isLoading ? null : _handleSendOtp,
                child: const Text(
                  'Resend OTP',
                  style: TextStyle(
                    color: Color(0xFF818CF8),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else
              Text(
                'Resend OTP in ${_resendCountdown}s',
                style: const TextStyle(
                  color: Color(0xFF818CF8),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 28),

        // Primary Verify Button (Disabled until all 6 digits entered)
        _buildPrimaryButton(
          label: 'Verify OTP',
          isLoading: _isLoading,
          onPressed: (_isOtpComplete && !_isLoading) ? _handleVerifyOtp : null,
        ),
        const SizedBox(height: 18),

        // Secondary Action: Change Email
        Center(
          child: TextButton(
            onPressed: () {
              _changeCardState(AuthCardState.forgotEmail, isForward: false);
            },
            style: TextButton.styleFrom(
              foregroundColor: Colors.white.withValues(alpha: 0.75),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            child: const Text(
              '← Change Email',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOtpBoxSection() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(6, (index) {
        return SizedBox(
          width: 48,
          height: 54,
          child: TextFormField(
            controller: _otpControllers[index],
            focusNode: _otpFocusNodes[index],
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 1,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
            ],
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.08),
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: Color(0xFF6366F1),
                  width: 2.0,
                ),
              ),
            ),
            onChanged: (value) {
              if (value.length > 1) {
                final digits = value.replaceAll(RegExp(r'\D'), '');
                if (digits.length >= 6) {
                  for (int i = 0; i < 6; i++) {
                    _otpControllers[i].text = digits[i];
                  }
                  _otpFocusNodes[5].requestFocus();
                  setState(() {});
                  return;
                }
              }

              if (value.isNotEmpty) {
                if (index < 5) {
                  _otpFocusNodes[index + 1].requestFocus();
                } else {
                  _otpFocusNodes[index].unfocus();
                }
              } else {
                if (index > 0) {
                  _otpFocusNodes[index - 1].requestFocus();
                }
              }
              setState(() {});
            },
          ),
        );
      }),
    );
  }

  // ── STATE 4 — RESET PASSWORD ───────────────────────────────────────────────

  Widget _buildResetPasswordStateContent() {
    return Form(
      key: _resetPasswordFormKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Create New Password',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Set a new password for your account',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.70),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 28),
          _buildErrorBanner(),

          // New Password Field
          _buildInputLabel('New Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _newPasswordController,
            hintText: 'New password',
            icon: LucideIcons.lock,
            obscureText: _obscureNewPassword,
            suffixIcon:
                _obscureNewPassword ? LucideIcons.eye : LucideIcons.eyeOff,
            onSuffixTap: () {
              setState(() {
                _obscureNewPassword = !_obscureNewPassword;
              });
            },
            onChanged: (val) => setState(() {}),
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Please enter a new password';
              }
              if (val.length < 8) {
                return 'Minimum 8 characters required';
              }
              return null;
            },
          ),
          _buildPasswordStrengthIndicator(_newPasswordController.text),
          const SizedBox(height: 20),

          // Confirm Password Field
          _buildInputLabel('Confirm Password'),
          const SizedBox(height: 8),
          _buildTextField(
            controller: _confirmPasswordController,
            hintText: 'Confirm password',
            icon: LucideIcons.lock,
            obscureText: _obscureConfirmPassword,
            suffixIcon:
                _obscureConfirmPassword ? LucideIcons.eye : LucideIcons.eyeOff,
            onSuffixTap: () {
              setState(() {
                _obscureConfirmPassword = !_obscureConfirmPassword;
              });
            },
            validator: (val) {
              if (val == null || val.isEmpty) {
                return 'Please confirm your password';
              }
              if (val != _newPasswordController.text) {
                return 'Passwords do not match';
              }
              return null;
            },
          ),
          const SizedBox(height: 28),

          // Update Password Button
          _buildPrimaryButton(
            label: 'Update Password',
            isLoading: _isLoading,
            onPressed: _isLoading ? null : _handleUpdatePassword,
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordStrengthIndicator(String password) {
    final strength = _calculatePasswordStrength(password);
    if (password.isEmpty) return const SizedBox.shrink();

    Color color;
    String label;
    double fraction;

    if (strength == 1) {
      color = const Color(0xFFEF4444);
      label = 'Weak Password';
      fraction = 0.33;
    } else if (strength == 2) {
      color = const Color(0xFFF59E0B);
      label = 'Medium Strength';
      fraction = 0.66;
    } else {
      color = const Color(0xFF10B981);
      label = 'Strong Password';
      fraction = 1.0;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  backgroundColor: Colors.white.withValues(alpha: 0.1),
                  color: color,
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── STATE 5 — SUCCESS STATE ────────────────────────────────────────────────

  Widget _buildSuccessStateContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Success Checkmark Badge
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF10B981).withValues(alpha: 0.15),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.40),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.30),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: const Icon(
            LucideIcons.checkCircle2,
            color: Color(0xFF34D399),
            size: 38,
          ),
        ),
        const SizedBox(height: 24),

        const Text(
          'Password Updated',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 10),

        Text(
          'Your password has been successfully updated.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 6),

        Text(
          'You can now login with your new password.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.60),
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 32),

        // Primary Button: Back to Login
        _buildPrimaryButton(
          label: 'Back to Login',
          isLoading: false,
          onPressed: _resetAllAuthData,
        ),
      ],
    );
  }

  // ── Helper Inputs ──────────────────────────────────────────────────────────

  Widget _buildInputLabel(String label) {
    return Text(
      label,
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.85),
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool obscureText = false,
    IconData? suffixIcon,
    VoidCallback? onSuffixTap,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      onChanged: onChanged,
      validator: validator,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.35),
          fontSize: 14,
        ),
        prefixIcon: Icon(
          icon,
          size: 18,
          color: Colors.white.withValues(alpha: 0.5),
        ),
        suffixIcon: suffixIcon != null
            ? IconButton(
                icon: Icon(
                  suffixIcon,
                  size: 18,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
                onPressed: onSuffixTap,
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.07),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: 0.12),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: 0.12),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: Color(0xFF6366F1),
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: const Color(0xFFEF4444).withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeaturePill({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: Colors.white.withValues(alpha: 0.85),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ContactChip({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 13,
          color: Colors.white.withValues(alpha: 0.65),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
