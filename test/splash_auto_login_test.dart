import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan_nota/features/auth/presentation/screens/auth_screen.dart';
import 'package:simpan_nota/features/profile/services/profile_repository.dart';
import 'package:simpan_nota/features/receipts/presentation/screens/home_screen.dart';
import 'package:simpan_nota/features/splash/presentation/screens/splash_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Session _createTestSession({int expiresInSeconds = 3600}) {
  final expiresAtSeconds =
      DateTime.now().millisecondsSinceEpoch ~/ 1000 + expiresInSeconds;
  final user = User.fromJson({
    'id': '11111111-2222-3333-4444-555555555555',
    'app_metadata': {'provider': 'google'},
    'user_metadata': {'full_name': 'Tester AutoLogin'},
    'aud': 'authenticated',
    'created_at': '2026-01-01T00:00:00.000Z',
  })!;
  return _FakeSession(
    isExpired: expiresInSeconds <= 0,
    expiresAt: expiresAtSeconds,
    user: user,
  );
}

class _FakeSession implements Session {
  @override
  final bool isExpired;
  @override
  final int? expiresAt;
  @override
  final User user;

  _FakeSession({
    required this.isExpired,
    required this.expiresAt,
    required this.user,
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGoTrueClient implements GoTrueClient {
  Session? _currentSession;
  final StreamController<AuthState> _authController =
      StreamController<AuthState>.broadcast();
  final Future<AuthResponse> Function()? onRefreshSession;
  final Future<void> Function(SignOutScope scope)? onSignOut;

  int refreshCallCount = 0;
  final List<SignOutScope> signOutScopes = [];

  _FakeGoTrueClient({
    Session? initialCurrentSession,
    this.onRefreshSession,
    this.onSignOut,
  }) : _currentSession = initialCurrentSession;

  void emitAuthState(AuthChangeEvent event, Session? session) {
    _currentSession = session;
    _authController.add(AuthState(event, session));
  }

  @override
  Session? get currentSession => _currentSession;

  @override
  User? get currentUser => _currentSession?.user;

  @override
  Stream<AuthState> get onAuthStateChange => _authController.stream;

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    refreshCallCount++;
    if (onRefreshSession != null) {
      final response = await onRefreshSession!();
      _currentSession = response.session;
      return response;
    }
    return AuthResponse(session: _currentSession, user: _currentSession?.user);
  }

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.global}) async {
    signOutScopes.add(scope);
    if (onSignOut != null) {
      await onSignOut!(scope);
    }
    _currentSession = null;
  }

  Future<void> closeTestStream() => _authController.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSupabaseClient implements SupabaseClient {
  @override
  final GoTrueClient auth;

  _FakeSupabaseClient(this.auth);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SplashScreen.hasActiveSupabaseSession Unit Tests', () {
    test('returns true immediately when active non-expired session exists', () async {
      final fakeAuth = _FakeGoTrueClient(
        initialCurrentSession: _createTestSession(expiresInSeconds: 3600),
      );
      addTearDown(fakeAuth.closeTestStream);

      final result = await SplashScreen.hasActiveSupabaseSession(
        authClient: fakeAuth,
      );

      expect(result, isTrue);
      expect(fakeAuth.refreshCallCount, 0);
    });

    test('waits for AuthChangeEvent.initialSession when currentSession is initially null', () async {
      final fakeAuth = _FakeGoTrueClient();
      addTearDown(fakeAuth.closeTestStream);

      Future<void>.delayed(const Duration(milliseconds: 25), () {
        fakeAuth.emitAuthState(
          AuthChangeEvent.initialSession,
          _createTestSession(expiresInSeconds: 3600),
        );
      });

      final result = await SplashScreen.hasActiveSupabaseSession(
        authClient: fakeAuth,
        initialSessionTimeout: const Duration(milliseconds: 500),
      );

      expect(result, isTrue);
    });

    test('returns false when no session exists after initialSession timeout', () async {
      final fakeAuth = _FakeGoTrueClient();
      addTearDown(fakeAuth.closeTestStream);

      final result = await SplashScreen.hasActiveSupabaseSession(
        authClient: fakeAuth,
        initialSessionTimeout: const Duration(milliseconds: 40),
      );

      expect(result, isFalse);
    });

    test('refreshes expired session during cold start and returns true on success', () async {
      final renewedSession = _createTestSession(expiresInSeconds: 3600);

      final fakeAuth = _FakeGoTrueClient(
        initialCurrentSession: _createTestSession(expiresInSeconds: -300),
        onRefreshSession: () async => AuthResponse(
          session: renewedSession,
          user: renewedSession.user,
        ),
      );
      addTearDown(fakeAuth.closeTestStream);

      final result = await SplashScreen.hasActiveSupabaseSession(
        authClient: fakeAuth,
      );

      expect(fakeAuth.refreshCallCount, 1);
      expect(result, isTrue);
    });

    test('returns false safely without crashing when refreshSession throws', () async {
      final fakeAuth = _FakeGoTrueClient(
        initialCurrentSession: _createTestSession(expiresInSeconds: -300),
        onRefreshSession: () async => throw const AuthException('Refresh token expired'),
      );
      addTearDown(fakeAuth.closeTestStream);

      final result = await SplashScreen.hasActiveSupabaseSession(
        authClient: fakeAuth,
      );

      expect(fakeAuth.refreshCallCount, 1);
      expect(result, isFalse);
    });
  });

  group('SplashScreen Auto-Login Navigation & Logout Clearing Tests', () {
    testWidgets('SplashScreen navigates to HomeScreen when active session exists', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SplashScreen(
              splashDuration: const Duration(milliseconds: 100),
              checkActiveSession: () async => true,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
    });

    testWidgets('SplashScreen navigates to WelcomeScreen (Auth flow) when no session exists', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: SplashScreen(
              splashDuration: const Duration(milliseconds: 100),
              checkActiveSession: () async => false,
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });

    test('ProfileRepository.signOut clears session globally and falls back to local signOut offline', () async {
      final fakeAuth = _FakeGoTrueClient(
        initialCurrentSession: _createTestSession(expiresInSeconds: 3600),
        onSignOut: (scope) async {
          if (scope == SignOutScope.global) {
            throw Exception('Network unreachable');
          }
        },
      );
      addTearDown(fakeAuth.closeTestStream);

      final repo = ProfileRepository(
        supabaseClient: _FakeSupabaseClient(fakeAuth),
      );

      expect(repo.isSessionActive, isTrue);
      await repo.signOut();

      expect(fakeAuth.signOutScopes, [SignOutScope.global, SignOutScope.local]);
      expect(repo.isSessionActive, isFalse);
    });
  });
}
