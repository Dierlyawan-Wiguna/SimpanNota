import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:simpan_nota/core/local/database_helper.dart';
import 'package:simpan_nota/core/services/app_logger.dart';
import 'package:simpan_nota/core/services/telegram_service.dart';
import 'package:simpan_nota/core/utils/file_upload_validator.dart';
import 'package:simpan_nota/features/auth/presentation/screens/auth_screen.dart';
import 'package:simpan_nota/features/profile/presentation/widgets/profile_form.dart';
import 'package:simpan_nota/features/profile/services/profile_repository.dart';
import 'package:simpan_nota/features/receipts/domain/category.dart';
import 'package:simpan_nota/features/receipts/domain/receipt.dart';
import 'package:simpan_nota/features/receipts/presentation/controllers/add_receipt_notifier.dart';
import 'package:simpan_nota/features/receipts/presentation/controllers/receipt_list_notifier.dart';
import 'package:simpan_nota/features/receipts/presentation/screens/add_receipt_screen.dart';
import 'package:simpan_nota/features/receipts/presentation/screens/home_screen.dart';
import 'package:simpan_nota/features/receipts/presentation/screens/receipt_detail_screen.dart';
import 'package:simpan_nota/features/receipts/services/receipt_repository.dart';

class _DelayedFakeReceiptRepo extends ReceiptRepository {
  int saveCallCount = 0;

  _DelayedFakeReceiptRepo() : super(DatabaseHelper.instance);

  @override
  Future<List<Category>> fetchCategories({
    bool simulateError = false,
    bool simulateEmpty = false,
  }) async {
    return Category.values;
  }

  @override
  Future<List<Receipt>> getReceipts() async => [];

  @override
  Future<Receipt> saveReceipt({
    required String namaBarang,
    required Category kategori,
    required String namaToko,
    required DateTime tanggalBeli,
    required int durasiGaransiBulan,
    int durasiGaransiHari = 0,
    required String fotoPath,
    String? fotoKartuGaransiPath,
  }) async {
    saveCallCount++;
    await Future.delayed(const Duration(milliseconds: 80));
    return Receipt(
      id: saveCallCount,
      productName: namaBarang.trim(),
      category: kategori,
      storeName: namaToko.trim(),
      purchaseDate: tanggalBeli,
      warrantyMonths: durasiGaransiBulan,
      warrantyDays: durasiGaransiHari,
      imagePath: fotoPath.trim(),
      warrantyCardPath: fotoKartuGaransiPath,
    );
  }
}

class _ConfigurableDeleteRepo extends ReceiptRepository {
  final bool shouldFailDelete;
  final List<Receipt> items;

  _ConfigurableDeleteRepo({
    required this.shouldFailDelete,
    required this.items,
  }) : super(DatabaseHelper.instance);

  @override
  Future<List<Receipt>> getReceipts() async => List<Receipt>.from(items);

  @override
  Future<int> deleteReceipt(int id) async {
    if (shouldFailDelete) {
      throw Exception('Simulated network error');
    }
    items.removeWhere((e) => e.id == id);
    return 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('Final Audit Unit Tests - Sanitization, Services & Controllers', () {
    test('TelegramService.formatWarrantyReminderMessage escapes Markdown & avoids locale crash', () {
      final receipt = Receipt(
        id: 10,
        productName: 'Laptop_ASUS *ROG* [Pro]',
        category: Category.elektronik,
        storeName: 'Toko_Maju `Servis`',
        purchaseDate: DateTime(2026, 1, 10),
        warrantyMonths: 12,
        imagePath: '/tmp/a.jpg',
      );

      final message = TelegramService.formatWarrantyReminderMessage(
        receipt: receipt,
        userName: 'Budi_Santoso',
      );

      expect(message, contains(r'Budi\_Santoso'));
      expect(message, contains(r'Laptop\_ASUS \*ROG\* \[Pro]'));
      expect(message, contains(r'Toko\_Maju \`Servis\`'));
      expect(message, contains('10 Januari 2026'));
    });

    test('ProfileRepository.isSessionActive is false when offline/guest', () {
      final repo = ProfileRepository();
      expect(repo.isSessionActive, isFalse);
    });

    test('FileUploadValidator.sanitizeFileName extracts basename across Windows & Unix paths', () {
      expect(
        FileUploadValidator.sanitizeFileName(r'E:\Folder\Sub Folder\nota*baru?.png'),
        'nota_baru_.png',
      );
      expect(
        FileUploadValidator.sanitizeFileName('/var/mobile/Containers/struk.jpg'),
        'struk.jpg',
      );
    });

    test('AddReceiptNotifier rejects whitespace-only imagePath and trims inputs', () async {
      final fakeRepo = _DelayedFakeReceiptRepo();
      final container = ProviderContainer(
        overrides: [receiptRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(addReceiptNotifierProvider.notifier);

      final rejected = await notifier.submitReceipt(
        productName: '  Keyboard Mechanical  ',
        selectedCategory: Category.elektronik,
        storeName: '  Toko Gaming  ',
        purchaseDate: DateTime.now(),
        warrantyMonths: 6,
        warrantyDays: 0,
        imagePath: '   ',
      );
      expect(rejected, isNull);
      expect(
        container.read(addReceiptNotifierProvider).validationError,
        'Foto nota harus dilampirkan.',
      );

      final saved = await notifier.submitReceipt(
        productName: '  Keyboard Mechanical  ',
        selectedCategory: Category.elektronik,
        storeName: '  Toko Gaming  ',
        purchaseDate: DateTime.now(),
        warrantyMonths: 6,
        warrantyDays: 0,
        imagePath: '  /tmp/keyboard.jpg  ',
      );
      expect(saved, isNotNull);
      expect(saved!.productName, 'Keyboard Mechanical');
      expect(saved.storeName, 'Toko Gaming');
      expect(saved.imagePath, '/tmp/keyboard.jpg');
    });

    test('AddReceiptNotifier prevents duplicate concurrent submit (double-tap)', () async {
      final fakeRepo = _DelayedFakeReceiptRepo();
      final container = ProviderContainer(
        overrides: [receiptRepositoryProvider.overrideWithValue(fakeRepo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(addReceiptNotifierProvider.notifier);

      final f1 = notifier.submitReceipt(
        productName: 'Monitor LG',
        selectedCategory: Category.elektronik,
        storeName: 'LG Official',
        purchaseDate: DateTime.now(),
        warrantyMonths: 12,
        warrantyDays: 0,
        imagePath: '/tmp/monitor.jpg',
      );
      final f2 = notifier.submitReceipt(
        productName: 'Monitor LG',
        selectedCategory: Category.elektronik,
        storeName: 'LG Official',
        purchaseDate: DateTime.now(),
        warrantyMonths: 12,
        warrantyDays: 0,
        imagePath: '/tmp/monitor.jpg',
      );

      final results = await Future.wait([f1, f2]);
      expect(results.whereType<Receipt>().length, 1);
      expect(fakeRepo.saveCallCount, 1);
    });

    test('AppLogger.sanitizeSensitiveData masks emails, UUIDs, tokens, and chat IDs', () {
      const raw =
          'email=user.test@gmail.com user_id=12345678-1234-1234-1234-123456789abc telegram_chat_id=987654321 Authorization: Bearer secretToken123';
      final clean = AppLogger.sanitizeSensitiveData(raw);

      expect(clean.contains('user.test@gmail.com'), isFalse);
      expect(clean.contains('12345678-1234-1234-1234-123456789abc'), isFalse);
      expect(clean.contains('987654321'), isFalse);
      expect(clean.contains('secretToken123'), isFalse);
      expect(clean, contains('***321'));
    });
  });

  group('Final Audit Widget Tests - Overflow, Contrast & Edge Cases', () {
    testWidgets('LoginScreen renders on narrow 360dp screen in Dark Mode without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: const LoginScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Buka dialog Lupa Password lalu tutup untuk verifikasi controller disposal & tanpa overflow
      await tester.tap(find.text('Lupa Password?'));
      await tester.pumpAndSettle();
      expect(find.text('Lupa Password'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('ProfileForm renders cleanly inside AlertDialog on 360dp narrow screen', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: AlertDialog(
              content: SingleChildScrollView(
                child: ProfileForm(
                  initialName: 'Dierly',
                  initialPhone: '+628123456789',
                  onSubmit: (_) async {},
                  onCancel: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Telegram Bot Token (Kirim Otomatis)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen GridView at 600dp width renders without bottom RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(600, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final items = List.generate(
        4,
        (i) => Receipt(
          id: i + 1,
          productName: 'Barang Elektronik Panjang Sekali Nomor $i',
          category: Category.elektronik,
          storeName: 'Toko Resmi Indonesia Jaya $i',
          purchaseDate: DateTime.now(),
          warrantyMonths: 12,
          imagePath: '',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            filteredReceiptListProvider.overrideWithValue(AsyncValue.data(items)),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GridView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AddReceiptScreen rejects empty storeName even when address is filled & handles missing local file', (tester) async {
      final fakeRepo = _DelayedFakeReceiptRepo();
      final editMissingFileReceipt = Receipt(
        id: 55,
        productName: 'Mouse Gaming',
        category: Category.elektronik,
        storeName: 'Toko Lama (Jl. Merdeka No. 1)',
        purchaseDate: DateTime.now().subtract(const Duration(days: 5)),
        warrantyMonths: 12,
        imagePath: '/nonexistent/path/missing_photo.jpg',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [receiptRepositoryProvider.overrideWithValue(fakeRepo)],
          child: MaterialApp(
            home: AddReceiptScreen(receiptToEdit: editMissingFileReceipt),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('File foto lokal tidak ditemukan'), findsOneWidget);

      // Kosongkan Nama Toko sambil membiarkan Alamat Toko terisi
      final storeField = find.widgetWithText(TextField, 'Toko Lama');
      await tester.enterText(storeField, '   ');
      await tester.pump();

      final submitBtn = find.text('Simpan Perubahan');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Nama toko tidak boleh kosong.'), findsOneWidget);
      expect(fakeRepo.saveCallCount, 0);
    });

    testWidgets('ReceiptDetailScreen awaits deleteReceipt result and stays on screen when delete fails', (tester) async {
      final target = Receipt(
        id: 77,
        productName: 'Kamera Mirrorless',
        category: Category.elektronik,
        storeName: 'Focus Store',
        purchaseDate: DateTime(2026, 2, 1),
        warrantyMonths: 12,
        imagePath: '',
      );
      final failingRepo = _ConfigurableDeleteRepo(
        shouldFailDelete: true,
        items: [target],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [receiptRepositoryProvider.overrideWithValue(failingRepo)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => ReceiptDetailScreen(receipt: target),
                      ),
                    );
                  },
                  child: const Text('Buka Detail'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Detail'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      // Karena delete gagal, layar detail tetap terbuka dan muncul pesan error
      expect(find.text('Detail Nota'), findsOneWidget);
      expect(find.textContaining('Gagal menghapus nota'), findsOneWidget);
    });
  });
}
