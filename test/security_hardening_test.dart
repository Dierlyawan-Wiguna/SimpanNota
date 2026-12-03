import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan_nota/core/services/app_logger.dart';
import 'package:simpan_nota/features/profile/presentation/screens/system_log_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await AppLogger.clearLogs();
  });

  tearDown(() async {
    await AppLogger.clearLogs();
  });

  group('AppLogger.sanitizeSensitiveData - Email Masking Tests', () {
    test('masks standard email addresses preserving first 2 chars and domain', () {
      const raw = 'Mencoba login email: dierlyawanw@gmail.com';
      final sanitized = AppLogger.sanitizeSensitiveData(raw);

      expect(sanitized, 'Mencoba login email: di***@gmail.com');
      expect(sanitized, isNot(contains('dierlyawanw@gmail.com')));
    });

    test('masks short local-part emails safely', () {
      expect(
        AppLogger.sanitizeSensitiveData('User: ab@example.org'),
        'User: a***@example.org',
      );
      expect(
        AppLogger.sanitizeSensitiveData('User: x@example.org'),
        'User: ***@example.org',
      );
    });

    test('masks multiple email addresses in the same log message', () {
      const raw = 'Forward from alice.smith@company.co.id to bob.marley@yahoo.com';
      final sanitized = AppLogger.sanitizeSensitiveData(raw);

      expect(sanitized, 'Forward from al***@company.co.id to bo***@yahoo.com');
      expect(sanitized, isNot(contains('alice.smith')));
      expect(sanitized, isNot(contains('bob.marley')));
    });
  });

  group('AppLogger.sanitizeSensitiveData - UUID (user_id) Masking Tests', () {
    test('masks Supabase user_id UUID while keeping only edge chars', () {
      const uuid = '550e8400-e29b-41d4-a716-446655440000';
      final sanitized = AppLogger.sanitizeSensitiveData(
        'Login Supabase berhasil untuk user ID: $uuid',
      );

      expect(sanitized, contains('550e****-****-****-****-****0000'));
      expect(sanitized, isNot(contains('e29b-41d4-a716-44665544')));
      expect(sanitized, isNot(contains(uuid)));
    });

    test('masks uppercase and mixed-case UUIDs in error payloads', () {
      const uuidUpper = 'A1B2C3D4-E5F6-4789-ABCD-1234567890EF';
      final sanitized = AppLogger.sanitizeSensitiveData('user_id=$uuidUpper');

      expect(sanitized, 'user_id=A1B2****-****-****-****-****90EF');
      expect(sanitized, isNot(contains(uuidUpper)));
    });
  });

  group('AppLogger.sanitizeSensitiveData - Telegram Chat ID Masking Tests', () {
    test('masks positive telegram_chat_id leaving only last 3 digits', () {
      final sanitized = AppLogger.sanitizeSensitiveData('telegram_chat_id: 1227447571');
      expect(sanitized, 'telegram_chat_id: ***571');
      expect(sanitized, isNot(contains('1227447')));
    });

    test('masks negative supergroup telegram_chat_id leaving only last 3 digits', () {
      final sanitized = AppLogger.sanitizeSensitiveData('telegramChatId=-1001234567890');
      expect(sanitized, 'telegramChatId=***890');
      expect(sanitized, isNot(contains('1001234567')));
    });

    test('masks chat ID inside TelegramService operational log format', () {
      final msg1 = AppLogger.sanitizeSensitiveData(
        'Mengirim pesan otomatis ke Telegram Chat ID: 1227447571',
      );
      expect(msg1, 'Mengirim pesan otomatis ke Telegram Chat ID: ***571');

      final msg2 = AppLogger.sanitizeSensitiveData(
        'Pesan pengingat berhasil terkirim ke Telegram (987654321)',
      );
      expect(msg2, 'Pesan pengingat berhasil terkirim ke Telegram (***321)');

      final msg3 = AppLogger.sanitizeSensitiveData(
        'Chat ID "1227447571" tidak ditemukan',
      );
      expect(msg3, 'Chat ID "***571" tidak ditemukan');
    });
  });

  group('AppLogger.sanitizeSensitiveData - Token, API Key, Bearer & JWT Masking Tests', () {
    test('masks Bearer authorization tokens', () {
      const raw = 'HTTP header: Bearer abcdef123456.xyz789_secret';
      final sanitized = AppLogger.sanitizeSensitiveData(raw);

      expect(sanitized, 'HTTP header: Bearer [REDACTED]');
      expect(sanitized, isNot(contains('abcdef123456')));
    });

    test('masks standalone JWT tokens starting with eyJ', () {
      const jwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N';
      final sanitized = AppLogger.sanitizeSensitiveData('Session expired for $jwt');

      expect(sanitized, 'Session expired for [JWT_REDACTED]');
      expect(sanitized, isNot(contains('eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9')));
    });

    test('masks Telegram Bot API URL tokens and raw bot tokens', () {
      const botUrl = 'Request failed on https://api.telegram.org/bot123456789:AAH_SecretBotTokenValue12345/sendMessage';
      final sanitized = AppLogger.sanitizeSensitiveData(botUrl);

      expect(sanitized, contains('bot[REDACTED]'));
      expect(sanitized, isNot(contains('AAH_SecretBotTokenValue12345')));
    });

    test('masks Supabase publishable/secret keys even outside key=value pairs', () {
      const raw = 'Failed request using sb_publishable__UyBuJM44f3YybZoje4Lhg_iTrfHVqz on endpoint';
      final sanitized = AppLogger.sanitizeSensitiveData(raw);

      expect(sanitized, 'Failed request using [API_KEY_REDACTED] on endpoint');
      expect(sanitized, isNot(contains('UyBuJM44f3YybZoje4Lhg')));
    });

    test('masks key=value credentials (access_token, refresh_token, password, apiKey)', () {
      const raw = 'password=superSecret! access_token=tok_abc_123 apiKey: my_key_999';
      final sanitized = AppLogger.sanitizeSensitiveData(raw);

      expect(sanitized, contains('password=[REDACTED]'));
      expect(sanitized, contains('access_token=[REDACTED]'));
      expect(sanitized, contains('apiKey=[REDACTED]'));
      expect(sanitized, isNot(contains('superSecret!')));
      expect(sanitized, isNot(contains('tok_abc_123')));
      expect(sanitized, isNot(contains('my_key_999')));
    });
  });

  group('AppLogger End-to-End Logging & Export Sanitization Tests', () {
    test('AppLogger.error sanitizes message, error object, and stackTrace before storing', () {
      final trace = StackTrace.fromString(
        '#0 AuthService.login (email: dierlyawanw@gmail.com, user_id: 550e8400-e29b-41d4-a716-446655440000)',
      );

      AppLogger.error(
        'AUTH',
        'Login gagal untuk dierlyawanw@gmail.com',
        Exception('AuthException Bearer secret_jwt_token_value chat_id=1227447571'),
        trace,
      );

      final entry = AppLogger.inMemoryLogs.first;
      expect(entry.message, isNot(contains('dierlyawanw@gmail.com')));
      expect(entry.message, contains('di***@gmail.com'));
      expect(entry.error, isNot(contains('secret_jwt_token_value')));
      expect(entry.error, isNot(contains('1227447571')));
      expect(entry.error, contains('***571'));
      expect(entry.stackTrace, isNot(contains('dierlyawanw@gmail.com')));
      expect(entry.stackTrace, isNot(contains('550e8400-e29b-41d4-a716-446655440000')));
    });

    test('exportLogsAsText ensures all sensitive fields remain sanitized on export', () {
      final rawEntry = LogEntry(
        level: LogLevel.error,
        tag: 'SYNC',
        message: 'Sync error for user dierlyawanw@gmail.com',
        error: 'JWT eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjMifQ.sig failed for chat_id=1227447571',
      );

      final exported = AppLogger.exportLogsAsText(logs: [rawEntry]);
      expect(exported, contains('di***@gmail.com'));
      expect(exported, contains('[JWT_REDACTED]'));
      expect(exported, contains('***571'));
      expect(exported, isNot(contains('dierlyawanw@gmail.com')));
      expect(exported, isNot(contains('1227447571')));
    });
  });

  group('SystemLogScreen Security Hardening UI Tests', () {
    testWidgets('displays privacy security warning banner and copies sanitized logs', (tester) async {
      String? copiedClipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            final args = methodCall.arguments as Map<dynamic, dynamic>;
            copiedClipboardText = args['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      AppLogger.error(
        'AUTH',
        'Error akun dierlyawanw@gmail.com UUID 550e8400-e29b-41d4-a716-446655440000',
        'chat_id=1227447571 Bearer secret123',
      );

      await tester.pumpWidget(const MaterialApp(home: SystemLogScreen()));
      await tester.pumpAndSettle();

      // Peringatan keamanan wajib tampil
      expect(
        find.textContaining('Peringatan Keamanan: Data sensitif telah disamarkan otomatis'),
        findsOneWidget,
      );

      // Tekan tombol Salin Seluruh Log
      await tester.tap(find.byTooltip('Salin Log'));
      await tester.pumpAndSettle();

      expect(copiedClipboardText, isNotNull);
      expect(copiedClipboardText, contains('di***@gmail.com'));
      expect(copiedClipboardText, contains('***571'));
      expect(copiedClipboardText, isNot(contains('dierlyawanw@gmail.com')));
      expect(copiedClipboardText, isNot(contains('550e8400-e29b-41d4-a716-446655440000')));
      expect(copiedClipboardText, isNot(contains('secret123')));
    });
  });
}
