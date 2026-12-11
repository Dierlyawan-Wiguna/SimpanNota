import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/supabase_constants.dart';
import '../../../../core/navigation/fade_page_route.dart';
import '../../../../core/services/app_logger.dart';
import '../../../auth/presentation/screens/auth_screen.dart';
import '../../../receipts/presentation/screens/home_screen.dart';

/// Splash Screen dengan background gradasi linear biru premium dan pengecekan auto-login sesi Supabase
class SplashScreen extends StatefulWidget {
  final Duration splashDuration;
  final Future<bool> Function()? checkActiveSession;
  final WidgetBuilder? authenticatedBuilder;
  final WidgetBuilder? unauthenticatedBuilder;

  const SplashScreen({
    super.key,
    this.splashDuration = const Duration(milliseconds: 2500),
    this.checkActiveSession,
    this.authenticatedBuilder,
    this.unauthenticatedBuilder,
  });

  /// Memeriksa ketersediaan sesi Supabase aktif (termasuk `initialSession` & refresh token kedaluwarsa).
  static Future<bool> hasActiveSupabaseSession({
    GoTrueClient? authClient,
    Duration initialSessionTimeout = const Duration(milliseconds: 800),
  }) async {
    GoTrueClient? auth = authClient;
    if (auth == null) {
      if (!SupabaseConstants.isConfigured) return false;
      try {
        auth = Supabase.instance.client.auth;
      } catch (_) {
        return false;
      }
    }

    try {
      Session? session = auth.currentSession;

      if (session == null) {
        try {
          final authState = await auth.onAuthStateChange
              .firstWhere((state) => state.event == AuthChangeEvent.initialSession)
              .timeout(initialSessionTimeout);
          session = authState.session ?? auth.currentSession;
        } catch (_) {
          session = auth.currentSession;
        }
      }

      if (session == null) {
        return false;
      }

      final expiresAt = session.expiresAt;
      final isNearExpiry = expiresAt != null &&
          DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000)
              .isBefore(DateTime.now().add(const Duration(seconds: 60)));

      if (session.isExpired || isNearExpiry) {
        AppLogger.info(
          'AUTH',
          'Access token hampir/sudah kedaluwarsa saat cold start, mencoba refreshSession...',
        );
        try {
          final refreshed = await auth.refreshSession();
          session = refreshed.session ?? auth.currentSession;
        } catch (e, stack) {
          AppLogger.warning(
            'AUTH',
            'Gagal memperbarui sesi Supabase saat startup: $e',
            e,
            stack,
          );
          return false;
        }
      }

      final hasValidSession = session != null && !session.isExpired;
      if (hasValidSession) {
        AppLogger.info(
          'AUTH',
          'Sesi aktif ditemukan (${session.user.id}), mengarahkan ke HomeScreen.',
        );
      }
      return hasValidSession;
    } catch (e, stack) {
      AppLogger.warning('AUTH', 'Gagal memeriksa sesi awal Supabase: $e', e, stack);
      return false;
    }
  }

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  Timer? _navigationTimer;
  late final Future<bool> _sessionFuture;

  @override
  void initState() {
    super.initState();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );

    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutBack,
      ),
    );

    _animController.forward();

    // Resolusi sesi berjalan paralel sambil menampilkan animasi splash 2.5 detik
    _sessionFuture = widget.checkActiveSession != null
        ? widget.checkActiveSession!()
        : SplashScreen.hasActiveSupabaseSession();

    _navigationTimer = Timer(widget.splashDuration, _navigateNext);
  }

  Future<void> _navigateNext() async {
    bool isAuthenticated = false;
    try {
      isAuthenticated = await _sessionFuture;
    } catch (e, stack) {
      AppLogger.warning('AUTH', 'Error resolusi sesi di splash: $e', e, stack);
    }
    if (!mounted) return;

    final nextPage = isAuthenticated
        ? (widget.authenticatedBuilder?.call(context) ?? const HomeScreen())
        : (widget.unauthenticatedBuilder?.call(context) ?? const WelcomeScreen());

    Navigator.pushReplacement(
      context,
      FadePageRoute(page: nextPage),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0F172A), // Deep Slate Navy
              Color(0xFF1E3A8A), // Royal Blue
              Color(0xFF2563EB), // Vibrant Sapphire Blue
            ],
          ),
        ),
        child: SafeArea(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(),

                    // Logo Icon SimpanNota resmi
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: AppColors.accentBlue.withValues(alpha: 0.35),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          width: 104,
                          height: 104,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: const Icon(
                              Icons.receipt_long_rounded,
                              size: 48,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Teks Brand 'SimpanNota' dengan tipografi tebal dan elegan
                    const Text(
                      'SimpanNota',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Subtitle / Tagline
                    Text(
                      'Kelola Nota & Garansi Digital',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: Colors.white.withValues(alpha: 0.85),
                        letterSpacing: 0.5,
                      ),
                    ),

                    const Spacer(),

                    // Footer / Subtle Loading Indicator
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24.0),
                      child: Column(
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Aman • Terorganisir • Bebas Hilang',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.6),
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

