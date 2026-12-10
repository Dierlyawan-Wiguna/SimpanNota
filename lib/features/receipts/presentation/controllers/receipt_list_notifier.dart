import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/receipt.dart';
import '../../domain/warranty_status.dart';
import '../../services/receipt_repository.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/app_logger.dart';
import '../../domain/category.dart';

/// Ringkasan statistik garansi dari daftar nota pengguna (Small Feature P13)
class WarrantySummary {
  final int totalCount;
  final int activeCount;
  final int expiringSoonCount;
  final int expiredCount;

  const WarrantySummary({
    required this.totalCount,
    required this.activeCount,
    required this.expiringSoonCount,
    required this.expiredCount,
  });

  factory WarrantySummary.fromReceipts(List<Receipt> receipts, {DateTime? referenceDate}) {
    final ref = referenceDate ?? DateTime.now();
    int active = 0;
    int expiringSoon = 0;
    int expired = 0;

    for (final receipt in receipts) {
      switch (receipt.statusAsOf(ref)) {
        case WarrantyStatus.active:
          active++;
          break;
        case WarrantyStatus.expiringSoon:
          expiringSoon++;
          break;
        case WarrantyStatus.expired:
          expired++;
          break;
      }
    }

    return WarrantySummary(
      totalCount: receipts.length,
      activeCount: active,
      expiringSoonCount: expiringSoon,
      expiredCount: expired,
    );
  }
}

enum ReceiptSortOption {
  newest('Tanggal Beli (Terbaru)', Icons.calendar_today_rounded),
  oldest('Tanggal Beli (Terlama)', Icons.history_rounded),
  expiringSoon('Batas Garansi (Terdekat)', Icons.hourglass_bottom_rounded),
  alphabetical('Nama Barang (A - Z)', Icons.sort_by_alpha_rounded);

  final String label;
  final IconData icon;
  const ReceiptSortOption(this.label, this.icon);
}

class SortOptionNotifier extends Notifier<ReceiptSortOption> {
  @override
  ReceiptSortOption build() => ReceiptSortOption.newest;

  void select(ReceiptSortOption option) => state = option;

  void reset() => state = ReceiptSortOption.newest;
}

final sortOptionProvider =
    NotifierProvider<SortOptionNotifier, ReceiptSortOption>(SortOptionNotifier.new);

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void update(String query) => state = query;
}

final searchQueryProvider =
    NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

class SelectedCategoriesNotifier extends Notifier<Set<Category>> {
  @override
  Set<Category> build() => const <Category>{};

  void toggle(Category category) {
    final next = Set<Category>.from(state);
    if (!next.remove(category)) {
      next.add(category);
    }
    state = Set.unmodifiable(next);
  }

  void setAll(Set<Category> categories) {
    state = Set.unmodifiable(categories);
  }

  void clear() => state = const <Category>{};
}

final selectedCategoriesProvider =
    NotifierProvider<SelectedCategoriesNotifier, Set<Category>>(
  SelectedCategoriesNotifier.new,
);

class WarrantyStatusFiltersNotifier extends Notifier<Set<WarrantyStatus>> {
  @override
  Set<WarrantyStatus> build() => const <WarrantyStatus>{};

  void toggle(WarrantyStatus status) {
    final next = Set<WarrantyStatus>.from(state);
    if (!next.remove(status)) {
      next.add(status);
    }
    state = Set.unmodifiable(next);
  }

  /// Pintasan dari kartu ringkasan: aktifkan status tunggal atau reset jika diketuk ulang.
  void toggleQuickFilter(WarrantyStatus status) {
    if (state.length == 1 && state.contains(status)) {
      state = const <WarrantyStatus>{};
    } else {
      state = Set.unmodifiable({status});
    }
  }

  void setAll(Set<WarrantyStatus> statuses) {
    state = Set.unmodifiable(statuses);
  }

  void clear() => state = const <WarrantyStatus>{};
}

final selectedStatusFiltersProvider =
    NotifierProvider<WarrantyStatusFiltersNotifier, Set<WarrantyStatus>>(
  WarrantyStatusFiltersNotifier.new,
);

/// Jumlah total checkbox filter aktif (kategori + status garansi) untuk badge ikon filter.
final activeFilterCountProvider = Provider<int>((ref) {
  final categories = ref.watch(selectedCategoriesProvider);
  final statuses = ref.watch(selectedStatusFiltersProvider);
  return categories.length + statuses.length;
});

final receiptListProvider = AsyncNotifierProvider<ReceiptListNotifier, List<Receipt>>(() {
  return ReceiptListNotifier();
});

final warrantySummaryProvider = Provider<WarrantySummary>((ref) {
  final receiptsState = ref.watch(receiptListProvider);
  final receipts = receiptsState.asData?.value ?? const <Receipt>[];
  return WarrantySummary.fromReceipts(receipts);
});

final filteredReceiptListProvider = Provider<AsyncValue<List<Receipt>>>((ref) {
  final receiptsState = ref.watch(receiptListProvider);
  final searchQuery = ref.watch(searchQueryProvider).trim().toLowerCase();
  final selectedCategories = ref.watch(selectedCategoriesProvider);
  final selectedStatuses = ref.watch(selectedStatusFiltersProvider);
  final sortOption = ref.watch(sortOptionProvider);

  return receiptsState.whenData((receipts) {
    final filtered = receipts.where((receipt) {
      final matchesQuery = searchQuery.isEmpty ||
          receipt.productName.toLowerCase().contains(searchQuery) ||
          receipt.storeName.toLowerCase().contains(searchQuery);
      final matchesCategory =
          selectedCategories.isEmpty || selectedCategories.contains(receipt.category);
      final matchesStatus =
          selectedStatuses.isEmpty || selectedStatuses.contains(receipt.status);
      return matchesQuery && matchesCategory && matchesStatus;
    }).toList();

    switch (sortOption) {
      case ReceiptSortOption.expiringSoon:
        filtered.sort((a, b) => a.expirationDate.compareTo(b.expirationDate));
        break;
      case ReceiptSortOption.newest:
        filtered.sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
        break;
      case ReceiptSortOption.oldest:
        filtered.sort((a, b) => a.purchaseDate.compareTo(b.purchaseDate));
        break;
      case ReceiptSortOption.alphabetical:
        filtered.sort((a, b) => a.productName.toLowerCase().compareTo(b.productName.toLowerCase()));
        break;
    }

    return filtered;
  });
});

class ReceiptListNotifier extends AsyncNotifier<List<Receipt>> {
  @override
  Future<List<Receipt>> build() async {
    return _fetchReceipts();
  }

  Future<List<Receipt>> _fetchReceipts() async {
    final repository = ref.read(receiptRepositoryProvider);
    return await repository.getReceipts();
  }

  Future<void> loadReceipts({bool showLoading = true}) async {
    if (showLoading || !state.hasValue) {
      state = const AsyncValue.loading();
    }
    state = await AsyncValue.guard(() => _fetchReceipts());
  }

  Future<bool> deleteReceipt(int id) async {
    try {
      final repository = ref.read(receiptRepositoryProvider);
      await repository.deleteReceipt(id);
      await NotificationService().cancelNotification(id);
      if (!ref.mounted) return true;

      if (state.hasValue) {
        final updatedList =
            state.value!.where((receipt) => receipt.id != id).toList();
        state = AsyncValue.data(updatedList);
      }

      final refreshed = await AsyncValue.guard(() => _fetchReceipts());
      if (ref.mounted && refreshed.hasValue) {
        state = refreshed;
      }
      return true;
    } catch (e, stack) {
      AppLogger.error('RECEIPT', 'Gagal deleteReceipt: $e', e, stack);
      return false;
    }
  }
}
