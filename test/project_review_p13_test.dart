import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:simpan_nota/core/local/database_helper.dart';
import 'package:simpan_nota/core/services/telegram_service.dart';
import 'package:simpan_nota/core/utils/input_validator.dart';
import 'package:simpan_nota/features/receipts/domain/category.dart';
import 'package:simpan_nota/features/receipts/domain/receipt.dart';
import 'package:simpan_nota/features/receipts/domain/warranty_status.dart';
import 'package:simpan_nota/features/receipts/presentation/controllers/add_receipt_notifier.dart';
import 'package:simpan_nota/features/receipts/presentation/controllers/receipt_list_notifier.dart';
import 'package:simpan_nota/features/receipts/presentation/screens/home_screen.dart';
import 'package:simpan_nota/features/receipts/presentation/screens/receipt_detail_screen.dart';
import 'package:simpan_nota/features/receipts/services/receipt_repository.dart';

class _ThrowingHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw StateError('HTTP request should not have been called for invalid input');
  }
}

class _FakeReceiptRepo extends ReceiptRepository {
  final List<Receipt> items;
  final bool failDelete;

  _FakeReceiptRepo({required this.items, this.failDelete = false})
      : super(DatabaseHelper.instance);

  @override
  Future<List<Receipt>> getReceipts() async => items;

  @override
  Future<int> deleteReceipt(int id) async {
    if (failDelete) throw Exception('Simulated delete error');
    items.removeWhere((r) => r.id == id);
    return 1;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);
  });

  group('BUG-P13-04: Warranty & Purchase Date Validation Tests', () {
    final fixedToday = DateTime(2026, 12, 4);

    test('rejects null purchaseDate', () {
      expect(
        InputValidator.validateWarrantyInput(
          purchaseDate: null,
          warrantyMonths: 12,
          warrantyDays: 0,
          referenceDate: fixedToday,
        ),
        'Tanggal beli harus diisi.',
      );
    });

    test('rejects future purchaseDate', () {
      expect(
        InputValidator.validateWarrantyInput(
          purchaseDate: DateTime(2026, 12, 5),
          warrantyMonths: 12,
          warrantyDays: 0,
          referenceDate: fixedToday,
        ),
        'Tanggal beli tidak boleh di masa depan.',
      );
    });

    test('rejects negative warrantyMonths or warrantyDays', () {
      expect(
        InputValidator.validateWarrantyInput(
          purchaseDate: DateTime(2026, 12, 1),
          warrantyMonths: -1,
          warrantyDays: 10,
          referenceDate: fixedToday,
        ),
        'Durasi garansi tidak boleh bernilai negatif.',
      );
      expect(
        InputValidator.validateWarrantyInput(
          purchaseDate: DateTime(2026, 12, 1),
          warrantyMonths: 1,
          warrantyDays: -45,
          referenceDate: fixedToday,
        ),
        'Durasi garansi tidak boleh bernilai negatif.',
      );
    });

    test('rejects zero duration', () {
      expect(
        InputValidator.validateWarrantyInput(
          purchaseDate: DateTime(2026, 12, 1),
          warrantyMonths: 0,
          warrantyDays: 0,
          referenceDate: fixedToday,
        ),
        'Durasi garansi (bulan/hari) tidak boleh kosong atau 0.',
      );
    });

    test('accepts today purchaseDate with positive warranty', () {
      expect(
        InputValidator.validateWarrantyInput(
          purchaseDate: fixedToday,
          warrantyMonths: 0,
          warrantyDays: 7,
          referenceDate: fixedToday,
        ),
        isNull,
      );
    });

    test('AddReceiptNotifier.submitReceipt blocks negative warranty duration', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final result = await container.read(addReceiptNotifierProvider.notifier).submitReceipt(
            productName: 'Mouse Wireless',
            selectedCategory: Category.elektronik,
            storeName: 'Toko Jaya',
            purchaseDate: DateTime(2026, 11, 1),
            warrantyMonths: 1,
            warrantyDays: -45,
            imagePath: '/mock/mouse.jpg',
          );

      expect(result, isNull);
      expect(
        container.read(addReceiptNotifierProvider).validationError,
        'Durasi garansi tidak boleh bernilai negatif.',
      );
    });
  });

  group('BUG-P13-05: TelegramService Empty Message & Repository Delete Result Tests', () {
    test('TelegramService.sendAutomatedMessage fails fast on whitespace message without HTTP call', () async {
      TelegramService.client = _ThrowingHttpClient();

      final result = await TelegramService.sendAutomatedMessage(
        chatId: '1227447571',
        message: '   \n  ',
        botToken: '123456:VALID_TOKEN',
      );

      expect(result.isSuccess, isFalse);
      expect(result.status, TelegramSendStatus.error);
      expect(result.message, contains('tidak boleh kosong'));
    });

    test('ReceiptListNotifier.deleteReceipt returns false when repository fails and true when it succeeds', () async {
      final failingRepo = _FakeReceiptRepo(
        items: [
          Receipt(
            id: 1,
            productName: 'Test Item',
            category: Category.elektronik,
            storeName: 'Store A',
            purchaseDate: DateTime(2026, 1, 1),
            warrantyMonths: 12,
            imagePath: '/mock/a.jpg',
          ),
        ],
        failDelete: true,
      );

      final containerFail = ProviderContainer(
        overrides: [receiptRepositoryProvider.overrideWithValue(failingRepo)],
      );
      addTearDown(containerFail.dispose);

      await containerFail.read(receiptListProvider.future);
      final deleteResultFail = await containerFail.read(receiptListProvider.notifier).deleteReceipt(1);
      expect(deleteResultFail, isFalse);

      final okRepo = _FakeReceiptRepo(
        items: [
          Receipt(
            id: 2,
            productName: 'Item B',
            category: Category.elektronik,
            storeName: 'Store B',
            purchaseDate: DateTime(2026, 1, 1),
            warrantyMonths: 12,
            imagePath: '/mock/b.jpg',
          ),
        ],
        failDelete: false,
      );
      final containerOk = ProviderContainer(
        overrides: [receiptRepositoryProvider.overrideWithValue(okRepo)],
      );
      addTearDown(containerOk.dispose);

      await containerOk.read(receiptListProvider.future);
      final deleteResultOk = await containerOk.read(receiptListProvider.notifier).deleteReceipt(2);
      expect(deleteResultOk, isTrue);
      expect(okRepo.items, isEmpty);
    });
  });

  group('Small Feature 1 & BUG-P13-01/02: WarrantySummary, Status Filter & HomeScreen Tests', () {
    final now = DateTime.now();
    final activeReceipt = Receipt(
      id: 1,
      productName: 'Laptop ThinkPad',
      category: Category.elektronik,
      storeName: 'Lenovo Official',
      purchaseDate: now.subtract(const Duration(days: 10)),
      warrantyMonths: 12,
      imagePath: '/mock/thinkpad.jpg',
    );
    final expiringReceipt = Receipt(
      id: 2,
      productName: 'Blender Philips',
      category: Category.perabotan,
      storeName: 'Electronic City',
      purchaseDate: now.subtract(const Duration(days: 20)),
      warrantyMonths: 0,
      warrantyDays: 30, // ~10 days left -> expiringSoon
      imagePath: '/mock/blender.jpg',
    );
    final expiredReceipt = Receipt(
      id: 3,
      productName: 'Headphone Lama',
      category: Category.elektronik,
      storeName: 'Tokopedia',
      purchaseDate: DateTime(2022, 1, 1),
      warrantyMonths: 6,
      imagePath: '/mock/headphone.jpg',
    );

    final allReceipts = [activeReceipt, expiringReceipt, expiredReceipt];

    test('WarrantySummary.fromReceipts computes accurate counts across all statuses', () {
      final summary = WarrantySummary.fromReceipts(allReceipts);
      expect(summary.totalCount, 3);
      expect(summary.activeCount, 1);
      expect(summary.expiringSoonCount, 1);
      expect(summary.expiredCount, 1);
    });

    test('filteredReceiptListProvider trims search query and filters by status', () async {
      final repo = _FakeReceiptRepo(items: List.of(allReceipts));
      final container = ProviderContainer(
        overrides: [receiptRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(receiptListProvider.future);

      // Search with trailing spaces
      container.read(searchQueryProvider.notifier).update('  thinkpad   ');
      final searchResult = container.read(filteredReceiptListProvider).value!;
      expect(searchResult.length, 1);
      expect(searchResult.first.productName, 'Laptop ThinkPad');

      // Clear search and filter by WarrantyStatus.expired
      container.read(searchQueryProvider.notifier).update('');
      container
          .read(selectedStatusFiltersProvider.notifier)
          .toggleQuickFilter(WarrantyStatus.expired);
      final expiredOnly = container.read(filteredReceiptListProvider).value!;
      expect(expiredOnly.length, 1);
      expect(expiredOnly.first.productName, 'Headphone Lama');
    });

    testWidgets(
      'HomeScreen uses quick-filter summary cards, hides horizontal chip rows, and syncs with unified Filter & Sort bottom sheet',
      (tester) async {
        tester.view.physicalSize = const Size(420, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = _FakeReceiptRepo(items: List.of(allReceipts));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [receiptRepositoryProvider.overrideWithValue(repo)],
            child: const MaterialApp(home: HomeScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Horizontal chip rows removed
        expect(find.byType(ChoiceChip), findsNothing);

        // Summary counts visible
        expect(find.bySemanticsLabel(RegExp(r'Ringkasan Total: 3 nota')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'Ringkasan Aktif: 1 nota')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'Ringkasan Segera Habis: 1 nota')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'Ringkasan Kedaluwarsa: 1 nota')), findsOneWidget);

        // Badge hidden initially when no checkboxes active
        expect(find.byKey(const Key('filter_badge')), findsNothing);

        // Tap summary quick card 'Kedaluwarsa' -> filters immediately & badge shows 1
        final expiredCard = find.bySemanticsLabel(RegExp(r'Ringkasan Kedaluwarsa: 1 nota'));
        await tester.tap(expiredCard);
        await tester.pumpAndSettle();

        expect(find.text('Headphone Lama'), findsOneWidget);
        expect(find.text('Laptop ThinkPad'), findsNothing);
        expect(find.byKey(const Key('filter_badge')), findsOneWidget);
        expect(find.descendant(of: find.byKey(const Key('filter_badge')), matching: find.text('1')), findsOneWidget);

        // Open Bottom Sheet -> 'Kedaluwarsa' checkbox should already be checked in sync
        await tester.tap(find.byKey(const Key('filter_sort_button')));
        await tester.pumpAndSettle();

        expect(find.text('Filter & Urutkan'), findsOneWidget);
        expect(find.text('Urutkan'), findsOneWidget);
        expect(find.text('Kategori Barang'), findsOneWidget);
        expect(find.text('Status Garansi'), findsOneWidget);

        final bottomSheet = find.byType(BottomSheet);
        final sheetCheckboxes = tester.widgetList<Checkbox>(
          find.descendant(of: bottomSheet, matching: find.byType(Checkbox)),
        ).toList();
        // Last 3 checkboxes belong to Status Garansi: Aktif, Segera Habis, Kedaluwarsa
        expect(sheetCheckboxes.last.value, isTrue);

        // Close sheet, re-tap Kedaluwarsa card -> resets status filter back to all
        await tester.tap(find.byTooltip('Tutup'));
        await tester.pumpAndSettle();

        await tester.tap(expiredCard);
        await tester.pumpAndSettle();

        expect(find.text('Headphone Lama'), findsOneWidget);
        expect(find.text('Laptop ThinkPad'), findsOneWidget);
        expect(find.text('Blender Philips'), findsOneWidget);
        expect(find.byKey(const Key('filter_badge')), findsNothing);

        // Search non-matching text to verify empty filter state + reset button
        await tester.enterText(find.byType(TextField), 'TidakAdaProdukIni');
        await tester.pumpAndSettle();

        expect(find.text('Tidak Ada Nota yang Cocok'), findsOneWidget);
        expect(find.text('Reset Filter'), findsOneWidget);

        await tester.tap(find.text('Reset Filter'));
        await tester.pumpAndSettle();

        expect(find.text('Laptop ThinkPad'), findsOneWidget);
        expect(find.text('Blender Philips'), findsOneWidget);
        expect(find.text('Headphone Lama'), findsOneWidget);
      },
    );

    testWidgets(
      'Filter & Sort bottom sheet supports multi-select checkboxes, Batas Garansi (Terdekat) sorting, badge count, and Reset',
      (tester) async {
        tester.view.physicalSize = const Size(420, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = _FakeReceiptRepo(items: List.of(allReceipts));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [receiptRepositoryProvider.overrideWithValue(repo)],
            child: const MaterialApp(home: HomeScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // Open Filter & Sort Bottom Sheet
        await tester.tap(find.byKey(const Key('filter_sort_button')));
        await tester.pumpAndSettle();

        // Select sort: Batas Garansi (Terdekat)
        await tester.tap(find.text('Batas Garansi (Terdekat)'));
        await tester.pump();

        // Multi-select categories: Elektronik + Perabotan
        final elektronikItem = find.text('Elektronik');
        await tester.ensureVisible(elektronikItem);
        await tester.tap(elektronikItem);

        final perabotanItem = find.text('Perabotan');
        await tester.ensureVisible(perabotanItem);
        await tester.tap(perabotanItem);

        // Multi-select statuses inside bottom sheet: Aktif + Segera Habis
        final bottomSheet = find.byType(BottomSheet);
        final activeCheckboxText = find.descendant(of: bottomSheet, matching: find.text('Aktif'));
        await tester.ensureVisible(activeCheckboxText);
        await tester.tap(activeCheckboxText);

        final expiringCheckboxText = find.descendant(
          of: bottomSheet,
          matching: find.text('Segera Habis'),
        );
        await tester.ensureVisible(expiringCheckboxText);
        await tester.tap(expiringCheckboxText);
        await tester.pump();

        // Tap Terapkan
        await tester.tap(find.text('Terapkan'));
        await tester.pumpAndSettle();

        // Badge count should be 4 (2 categories + 2 statuses)
        expect(find.descendant(of: find.byKey(const Key('filter_badge')), matching: find.text('4')), findsOneWidget);

        // Headphone Lama (Kedaluwarsa) excluded by Status Garansi; Blender Philips & Laptop ThinkPad shown
        expect(find.text('Headphone Lama'), findsNothing);
        expect(find.text('Blender Philips'), findsOneWidget);
        expect(find.text('Laptop ThinkPad'), findsOneWidget);

        // Verify order: Blender Philips expires sooner than Laptop ThinkPad
        final blenderY = tester.getTopLeft(find.text('Blender Philips')).dy;
        final laptopY = tester.getTopLeft(find.text('Laptop ThinkPad')).dy;
        expect(blenderY, lessThan(laptopY));

        // Open sheet again and tap Reset -> Terapkan
        await tester.tap(find.byKey(const Key('filter_sort_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Reset'));
        await tester.pump();
        await tester.tap(find.text('Terapkan'));
        await tester.pumpAndSettle();

        // All checkboxes cleared, badge gone, all 3 receipts visible again
        expect(find.byKey(const Key('filter_badge')), findsNothing);
        expect(find.text('Headphone Lama'), findsOneWidget);
        expect(find.text('Blender Philips'), findsOneWidget);
        expect(find.text('Laptop ThinkPad'), findsOneWidget);
      },
    );

    testWidgets('HomeScreen handles multiple receipts with null ID without Duplicate Key crash', (tester) async {
      final nullIdReceipts = [
        Receipt(
          id: null,
          productName: 'Item Null 1',
          category: Category.elektronik,
          storeName: 'Toko 1',
          purchaseDate: DateTime(2026, 5, 1),
          warrantyMonths: 12,
          imagePath: '',
        ),
        Receipt(
          id: null,
          productName: 'Item Null 2',
          category: Category.lainnya,
          storeName: 'Toko 2',
          purchaseDate: DateTime(2026, 5, 2),
          warrantyMonths: 6,
          imagePath: '',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            filteredReceiptListProvider.overrideWithValue(AsyncValue.data(nullIdReceipts)),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Item Null 1'), findsOneWidget);
      expect(find.text('Item Null 2'), findsOneWidget);
    });
  });

  group('Small Feature 2 & BUG-P13-03: Copy Warranty Summary & Missing Local Image Tests', () {
    test('Receipt.toWarrantySummaryText formats active and expired summaries deterministically', () {
      final r = Receipt(
        id: 10,
        productName: 'MacBook Pro M3',
        category: Category.elektronik,
        storeName: 'iBox Indonesia',
        purchaseDate: DateTime(2026, 1, 10),
        warrantyMonths: 12,
        imagePath: '/mock/mbp.jpg',
      );

      final activeText = r.toWarrantySummaryText(referenceDate: DateTime(2026, 12, 1));
      expect(activeText, contains('MacBook Pro M3'));
      expect(activeText, contains('iBox Indonesia'));
      expect(activeText, contains('Elektronik'));
      expect(activeText, contains('10 Januari 2026'));
      expect(activeText, contains('12 Bulan'));
      expect(activeText, contains('10 Januari 2027'));
      expect(activeText, contains('Aktif (40 hari tersisa)'));

      final expiredText = r.toWarrantySummaryText(referenceDate: DateTime(2027, 1, 15));
      expect(expiredText, contains('Kedaluwarsa (Kedaluwarsa 5 hari lalu)'));
    });

    testWidgets('ReceiptDetailScreen displays missing local file placeholder and copies warranty summary', (tester) async {
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            copiedText = (methodCall.arguments as Map<dynamic, dynamic>)['text'] as String?;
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

      final receiptWithMissingFile = Receipt(
        id: 99,
        productName: 'Kamera Fujifilm X-T5',
        category: Category.elektronik,
        storeName: 'DOSS Camera',
        purchaseDate: DateTime(2026, 6, 1),
        warrantyMonths: 12,
        imagePath: '/nonexistent/path/fujifilm_deleted.jpg',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ReceiptDetailScreen(receipt: receiptWithMissingFile),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // BUG-P13-03: Informative placeholder shown for missing local image
      expect(find.text('File foto lokal tidak ditemukan di perangkat.'), findsOneWidget);

      // Small Feature 2: Copy Warranty Summary button copies formatted summary
      final copyBtn = find.text('Salin Ringkasan Garansi');
      await tester.ensureVisible(copyBtn);
      await tester.tap(copyBtn);
      await tester.pumpAndSettle();

      expect(copiedText, isNotNull);
      expect(copiedText, contains('RINGKASAN INFO GARANSI - SIMPANNOTA'));
      expect(copiedText, contains('Kamera Fujifilm X-T5'));
      expect(copiedText, contains('DOSS Camera'));
      expect(find.text('Ringkasan info garansi berhasil disalin ke clipboard!'), findsOneWidget);
    });
  });
}
