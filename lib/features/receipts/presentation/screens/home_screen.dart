import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/navigation/fade_page_route.dart';
import '../../../../core/utils/app_snackbar.dart';
import '../../../../core/widgets/customer_service_button.dart';
import '../../domain/receipt.dart';
import '../../domain/warranty_status.dart';
import '../controllers/receipt_list_notifier.dart';
import '../widgets/category_chips.dart';
import '../widgets/receipt_card.dart';
import 'add_receipt_screen.dart';
import 'receipt_detail_screen.dart';
import '../../../profile/presentation/screens/profile_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(searchQueryProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetAllFilters() {
    _searchController.clear();
    ref.read(searchQueryProvider.notifier).update('');
    ref.read(selectedCategoryProvider.notifier).select(null);
    ref.read(selectedStatusFilterProvider.notifier).select(null);
  }

  Widget _buildDismissibleReceipt(
    BuildContext context,
    Receipt receipt, {
    required bool isGrid,
  }) {
    final dismissibleKey = ValueKey(
      'receipt_${receipt.id ?? identityHashCode(receipt)}_${receipt.purchaseDate.millisecondsSinceEpoch}',
    );

    return Dismissible(
      key: dismissibleKey,
      direction: DismissDirection.endToStart,
      background: Container(
        margin: isGrid ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.statusExpired,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20.0),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 28),
      ),
      confirmDismiss: (direction) async {
        if (receipt.id == null) {
          if (mounted) {
            AppSnackBar.showError(context, 'Nota belum memiliki ID sinkronisasi untuk dihapus.');
          }
          return false;
        }
        final success = await ref.read(receiptListProvider.notifier).deleteReceipt(receipt.id!);
        if (!success && context.mounted) {
          AppSnackBar.showError(context, 'Gagal menghapus ${receipt.productName}. Periksa koneksi Anda.');
        }
        return success;
      },
      onDismissed: (direction) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.delete_outline, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(child: Text('${receipt.productName} berhasil dihapus')),
              ],
            ),
            backgroundColor: AppColors.primaryNavy,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      child: ReceiptCard(
        receipt: receipt,
        margin: isGrid ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: () {
          Navigator.push(
            context,
            FadePageRoute(
              page: ReceiptDetailScreen(receipt: receipt),
            ),
          );
        },
      ),
    );
  }

  Widget _buildWarrantySummaryHeader(
    BuildContext context,
    WarrantySummary summary,
    WarrantyStatus? selectedStatus, {
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? AppColors.darkBorder : AppColors.cardBorder,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.2) : AppColors.shadowColor,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            _buildStatTile(
              label: 'Total',
              count: summary.totalCount,
              color: isDark ? const Color(0xFF38BDF8) : AppColors.primaryBlue,
              isSelected: selectedStatus == null,
              isDark: isDark,
              onTap: () => ref.read(selectedStatusFilterProvider.notifier).select(null),
            ),
            const SizedBox(width: 6),
            _buildStatTile(
              label: 'Aktif',
              count: summary.activeCount,
              color: AppColors.statusActive,
              isSelected: selectedStatus == WarrantyStatus.active,
              isDark: isDark,
              onTap: () => ref.read(selectedStatusFilterProvider.notifier).select(WarrantyStatus.active),
            ),
            const SizedBox(width: 6),
            _buildStatTile(
              label: 'Segera Habis',
              count: summary.expiringSoonCount,
              color: AppColors.statusExpiring,
              isSelected: selectedStatus == WarrantyStatus.expiringSoon,
              isDark: isDark,
              onTap: () => ref.read(selectedStatusFilterProvider.notifier).select(WarrantyStatus.expiringSoon),
            ),
            const SizedBox(width: 6),
            _buildStatTile(
              label: 'Kedaluwarsa',
              count: summary.expiredCount,
              color: AppColors.statusExpired,
              isSelected: selectedStatus == WarrantyStatus.expired,
              isDark: isDark,
              onTap: () => ref.read(selectedStatusFilterProvider.notifier).select(WarrantyStatus.expired),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatTile({
    required String label,
    required int count,
    required Color color,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: 'Ringkasan $label: $count nota',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: isSelected
                  ? color.withValues(alpha: isDark ? 0.22 : 0.12)
                  : (isDark ? AppColors.darkBackground.withValues(alpha: 0.45) : AppColors.background),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? color.withValues(alpha: 0.65)
                    : (isDark ? AppColors.darkBorder : AppColors.cardBorder),
                width: isSelected ? 1.2 : 0.8,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isDark ? AppColors.darkTextSecondary : AppColors.textGrey,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusFilterChips(
    WarrantyStatus? selectedStatus, {
    required bool isDark,
  }) {
    final statusOptions = <(WarrantyStatus?, String, Color)>[
      (null, 'Semua', isDark ? const Color(0xFF0284C7) : AppColors.primaryBlue),
      (WarrantyStatus.active, 'Aktif', AppColors.statusActive),
      (WarrantyStatus.expiringSoon, 'Segera Habis', AppColors.statusExpiring),
      (WarrantyStatus.expired, 'Kedaluwarsa', AppColors.statusExpired),
    ];

    return SizedBox(
      height: 36,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: statusOptions.map((item) {
            final status = item.$1;
            final label = item.$2;
            final activeColor = item.$3;
            final isSelected = selectedStatus == status;

            return Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Semantics(
                button: true,
                selected: isSelected,
                label: 'Filter status garansi $label',
                child: ChoiceChip(
                  label: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : (isDark ? AppColors.darkTextSecondary : AppColors.textBody),
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: activeColor,
                  backgroundColor: isDark ? AppColors.darkSurface : AppColors.surface,
                  side: BorderSide(
                    color: isSelected
                        ? activeColor
                        : (isDark ? AppColors.darkBorder : AppColors.cardBorder),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  onSelected: (selected) {
                    if (selected) {
                      ref.read(selectedStatusFilterProvider.notifier).select(status);
                    }
                  },
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final receiptListState = ref.watch(filteredReceiptListProvider);
    final baseReceiptsState = ref.watch(receiptListProvider);
    final searchQuery = ref.watch(searchQueryProvider);
    final selectedCategory = ref.watch(selectedCategoryProvider);
    final selectedStatus = ref.watch(selectedStatusFilterProvider);

    ref.listen<String>(searchQueryProvider, (_, next) {
      if (_searchController.text != next) {
        _searchController.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
      }
    });

    final summarySource =
        baseReceiptsState.asData?.value ?? receiptListState.asData?.value ?? const <Receipt>[];
    final summary = WarrantySummary.fromReceipts(summarySource);
    final hasActiveFilter =
        searchQuery.trim().isNotEmpty || selectedCategory != null || selectedStatus != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SimpanNota',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
            Text(
              'Daftar Nota & Dokumen Garansi',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: isDark ? const Color(0xFF1E293B) : AppColors.primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Semantics(
              label: 'Profil Pengguna',
              hint: 'Ketuk untuk melihat informasi profil, ganti kata sandi, atau keluar akun',
              button: true,
              child: IconButton(
                icon: const Icon(Icons.account_circle_outlined, size: 28),
                tooltip: 'Profil Saya',
                onPressed: () {
                  Navigator.push(
                    context,
                    FadePageRoute(page: const ProfileScreen()),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 8.0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Kolom pencarian nota',
                    hint: 'Ketik nama barang atau toko untuk memfilter daftar nota',
                    textField: true,
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? AppColors.darkBorder : AppColors.cardBorder,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isDark ? Colors.black.withValues(alpha: 0.25) : AppColors.shadowColor,
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: TextField(
                        controller: _searchController,
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColors.textDark,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Cari barang atau toko...',
                          hintStyle: TextStyle(
                            color: isDark ? AppColors.darkTextMuted : AppColors.textMuted,
                            fontSize: 14,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: isDark ? AppColors.darkTextMuted : AppColors.textGrey,
                          ),
                          suffixIcon: searchQuery.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Hapus Pencarian',
                                  icon: Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                    color: isDark ? AppColors.darkTextMuted : AppColors.textGrey,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref.read(searchQueryProvider.notifier).update('');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        ),
                        onChanged: (value) {
                          ref.read(searchQueryProvider.notifier).update(value);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Tombol Sort / Urutan Nota
                PopupMenuButton<ReceiptSortOption>(
                  tooltip: 'Urutkan Nota',
                  initialValue: ref.watch(sortOptionProvider),
                  onSelected: (option) {
                    ref.read(sortOptionProvider.notifier).select(option);
                  },
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  color: isDark ? AppColors.darkSurface : AppColors.surface,
                  itemBuilder: (context) {
                    final currentSort = ref.watch(sortOptionProvider);
                    return ReceiptSortOption.values.map((option) {
                      final isSelected = currentSort == option;
                      final activeColor = isDark ? const Color(0xFF38BDF8) : AppColors.accentBlue;
                      final inactiveColor = isDark ? AppColors.darkTextMuted : AppColors.textGrey;
                      return PopupMenuItem<ReceiptSortOption>(
                        value: option,
                        child: Row(
                          children: [
                            Icon(
                              option.icon,
                              size: 18,
                              color: isSelected ? activeColor : inactiveColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                option.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: isSelected
                                      ? activeColor
                                      : (isDark ? Colors.white : null),
                                ),
                              ),
                            ),
                            if (isSelected)
                              Icon(Icons.check, size: 16, color: activeColor),
                          ],
                        ),
                      );
                    }).toList();
                  },
                  child: Container(
                    height: 48,
                    width: 48,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkSurface : AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? AppColors.darkBorder : AppColors.cardBorder,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark ? Colors.black.withValues(alpha: 0.25) : AppColors.shadowColor,
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          color: isDark ? const Color(0xFF38BDF8) : AppColors.primaryBlue,
                          size: 22,
                        ),
                        if (ref.watch(sortOptionProvider) != ReceiptSortOption.newest)
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF38BDF8) : AppColors.primaryBlue,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Small Feature P13: Kartu Ringkasan Garansi
          _buildWarrantySummaryHeader(
            context,
            summary,
            selectedStatus,
            isDark: isDark,
          ),

          // Filter Kategori
          const CategoryChips(),
          const SizedBox(height: 6),

          // Small Feature P13: Filter Status Garansi
          _buildStatusFilterChips(selectedStatus, isDark: isDark),
          const SizedBox(height: 6),

          Expanded(
            child: receiptListState.when(
              loading: () => const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text(
                      'Memuat data nota...',
                      style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.statusExpired,
                      size: 48,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.statusExpired),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      button: true,
                      label: 'Tombol coba lagi',
                      hint: 'Ketuk untuk memuat ulang daftar nota',
                      child: ElevatedButton(
                        onPressed: () {
                          ref.read(receiptListProvider.notifier).loadReceipts();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Coba Lagi'),
                      ),
                    ),
                  ],
                ),
              ),
              data: (receipts) {
                if (receipts.isEmpty) {
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : AppColors.lightBlue,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              hasActiveFilter
                                  ? Icons.filter_alt_off_outlined
                                  : Icons.receipt_long_outlined,
                              size: 48,
                              color: isDark ? const Color(0xFF38BDF8) : AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            hasActiveFilter
                                ? 'Tidak Ada Nota yang Cocok'
                                : 'Belum Ada Nota Tersimpan',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            hasActiveFilter
                                ? 'Coba ubah kata kunci pencarian atau reset filter aktif.'
                                : 'Ketuk tombol (+) di bawah untuk mulai menambah nota.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? const Color(0xFF94A3B8) : AppColors.textGrey,
                            ),
                          ),
                          if (hasActiveFilter) ...[
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: _resetAllFilters,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Reset Filter'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }

                // Layout Adaptif: Grid (>= 600px) vs List (< 600px)
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final isWideScreen = constraints.maxWidth >= 600;

                    if (isWideScreen) {
                      final crossAxisCount = constraints.maxWidth >= 900 ? 3 : 2;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          childAspectRatio: 3.2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: receipts.length,
                        itemBuilder: (context, index) {
                          final receipt = receipts[index];
                          return _buildDismissibleReceipt(context, receipt, isGrid: true);
                        },
                      );
                    } else {
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 96),
                        itemCount: receipts.length,
                        itemBuilder: (context, index) {
                          final receipt = receipts[index];
                          return _buildDismissibleReceipt(context, receipt, isGrid: false);
                        },
                      );
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CustomerServiceButton.floating(),
              const SizedBox(width: 16),
              Semantics(
                label: 'Tombol tambah nota',
                hint: 'Ketuk untuk membuka formulir penambahan nota baru',
                button: true,
                child: FloatingActionButton.extended(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  onPressed: () {
                    Navigator.push(
                      context,
                      FadePageRoute(page: const AddReceiptScreen()),
                    );
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Tambah Nota',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
