import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan_nota/features/profile/presentation/widgets/profile_form.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProfileForm Widget Tests', () {
    testWidgets(
      '1. Merender input nama, telepon, Telegram Chat ID, Bot Token, dan panduan 4 langkah yang dapat dibuka-tutup',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProfileForm(
                  initialName: 'Budi Santoso',
                  initialPhone: '+6281234567890',
                  initialTelegramChatId: '12345678',
                  initialTelegramBotToken: '998877:SECRET_TOKEN',
                  onSubmit: (_) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nama Pengguna'), findsOneWidget);
        expect(find.text('Nomor Telepon'), findsOneWidget);
        expect(find.text('Telegram Chat ID (Opsional)'), findsOneWidget);
        expect(
          find.text('Telegram Bot Token (Kirim Otomatis)'),
          findsOneWidget,
        );
        expect(find.widgetWithText(TextField, 'Budi Santoso'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, '12345678'), findsOneWidget);

        // Panel panduan awalnya tertutup (collapsed)
        expect(
          find.text('Cara Mendapatkan Chat ID & Bot Token (4 Langkah)'),
          findsOneWidget,
        );
        expect(find.text('Buka @userinfobot'), findsNothing);
        expect(find.text('Download Telegram'), findsNothing);

        // Buka panel panduan 4 langkah
        await tester.tap(
          find.text('Cara Mendapatkan Chat ID & Bot Token (4 Langkah)'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Langkah 1 — Ambil Chat ID'), findsOneWidget);
        expect(find.text('Langkah 2 — Buat Bot Baru'), findsOneWidget);
        expect(find.text('Langkah 3 — Aktifkan Bot (Wajib)'), findsOneWidget);
        expect(find.text('Langkah 4 — Simpan Konfigurasi'), findsOneWidget);
        expect(find.text('Buka @userinfobot'), findsOneWidget);
        expect(find.text('Buka @BotFather'), findsOneWidget);
        expect(find.text('Download Telegram'), findsOneWidget);
        expect(find.text('Simpan'), findsOneWidget);
      },
    );

    testWidgets('2. Validasi error lokal saat nama kosong', (tester) async {
      bool submitted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileForm(
                initialName: '',
                initialPhone: '',
                onSubmit: (_) async {
                  submitted = true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tekan tombol simpan
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Memastikan error validasi muncul dan submit tidak dipanggil
      expect(find.text('Nama pengguna tidak boleh kosong.'), findsOneWidget);
      expect(submitted, isFalse);
    });

    testWidgets('3. Validasi error lokal saat Telegram Chat ID bukan angka', (
      tester,
    ) async {
      bool submitted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileForm(
                initialName: 'Budi Santoso',
                initialPhone: '08123456789',
                initialTelegramChatId: 'telegram_user',
                onSubmit: (_) async {
                  submitted = true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tekan tombol simpan
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Memastikan error validasi Telegram Chat ID muncul
      expect(
        find.text('Telegram Chat ID hanya boleh berupa angka.'),
        findsOneWidget,
      );
      expect(submitted, isFalse);
    });

    testWidgets(
      '4. Submit berhasil memanggil callback onSubmit dengan format nomor dan telegramChatId yang benar',
      (tester) async {
        ProfileFormData? receivedData;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProfileForm(
                  initialName: 'Ahmad Yani',
                  initialPhone: '085712345678',
                  initialTelegramChatId: '987654321',
                  onSubmit: (data) async {
                    receivedData = data;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();

        expect(receivedData, isNotNull);
        expect(receivedData!.name, 'Ahmad Yani');
        expect(receivedData!.phone, '+6285712345678');
        expect(receivedData!.telegramChatId, '987654321');
      },
    );

    testWidgets(
      '5. Loading state menonaktifkan tombol dan menampilkan spinner',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProfileForm(
                  initialName: 'Budi',
                  initialPhone: '',
                  isLoading: true,
                  onSubmit: (_) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Simpan'), findsNothing);
      },
    );

    testWidgets('6. Tombol Batal memanggil callback onCancel', (tester) async {
      bool cancelled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileForm(
                initialName: 'Budi',
                initialPhone: '',
                onCancel: () => cancelled = true,
                onSubmit: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(cancelled, isTrue);
    });

    testWidgets(
      '7. Kolom Bot Token tertutup (obscureText) secara default dan dapat di-toggle tampil/sembunyi',
      (tester) async {
        ProfileFormData? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProfileForm(
                  initialName: 'Budi Santoso',
                  initialPhone: '08123456789',
                  initialTelegramBotToken: '123456:RAHASIA_TOKEN',
                  onSubmit: (data) async {
                    submitted = data;
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final botEditableFinder = find.descendant(
          of: find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label == 'Kolom input Telegram Bot Token',
          ),
          matching: find.byType(EditableText),
        );

        expect(
          tester.widget<EditableText>(botEditableFinder).obscureText,
          isTrue,
        );

        // Toggle untuk menampilkan token
        final toggleBtn = find.byKey(const Key('toggle_bot_token_visibility'));
        await tester.ensureVisible(toggleBtn);
        await tester.tap(toggleBtn);
        await tester.pump();
        expect(
          tester.widget<EditableText>(botEditableFinder).obscureText,
          isFalse,
        );

        // Toggle kembali untuk menyembunyikan token
        await tester.tap(toggleBtn);
        await tester.pump();
        expect(
          tester.widget<EditableText>(botEditableFinder).obscureText,
          isTrue,
        );

        // Submit tetap mengirimkan nilai Bot Token secara utuh
        await tester.ensureVisible(find.text('Simpan'));
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(submitted?.telegramBotToken, '123456:RAHASIA_TOKEN');
      },
    );
  });
}
