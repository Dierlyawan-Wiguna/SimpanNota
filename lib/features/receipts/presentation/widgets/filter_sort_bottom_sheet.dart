import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_colors.dart';
import '../../domain/category.dart';
import '../../domain/warranty_status.dart';
import '../controllers/receipt_list_notifier.dart';

/// Membuka modal bottom sheet terpadu untuk pengurutan dan filter multi-pilih.
Future<void> showFilterSortBottomSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const FilterSortBottomSheet(),
  );
}

class FilterSortBottomSheet extends ConsumerStatefulWidget {
  const FilterSortBottomSheet({super.key});

  @override
  ConsumerState<FilterSortBottomSheet> createState() =>
      _FilterSortBottomSheetState();
}

class _FilterSortBottomSheetState extends ConsumerState<FilterSortBottomSheet> {
  late ReceiptSortOption _tempSort;
  late Set<Category> _tempCategories;
  late Set<WarrantyStatus> _tempStatuses;

  static const _statusOptions = <(WarrantyStatus, String, Color)>[
    (WarrantyStatus.active, 'Aktif', AppColors.statusActive),
    (WarrantyStatus.expiringSoon, 'Segera Habis', AppColors.statusExpiring),
    (WarrantyStatus.expired, 'Kedaluwarsa', AppColors.statusExpired),
  ];

  @override
  void initState() {
    super.initState();
    _tempSort = ref.read(sortOptionProvider);
    _tempCategories = Set<Category>.from(ref.read(selectedCategoriesProvider));
    _tempStatuses = Set<WarrantyStatus>.from(
      ref.read(selectedStatusFiltersProvider),
    );
  }

  void _toggleCategory(Category category) {
    setState(() {
      if (!_tempCategories.remove(category)) {
        _tempCategories.add(category);
      }
    });
  }

  void _toggleStatus(WarrantyStatus status) {
    setState(() {
      if (!_tempStatuses.remove(status)) {
        _tempStatuses.add(status);
      }
    });
  }

  void _handleReset() {
    setState(() {
      _tempSort = ReceiptSortOption.newest;
      _tempCategories.clear();
      _tempStatuses.clear();
    });
  }

  void _handleApply() {
    ref.read(sortOptionProvider.notifier).select(_tempSort);
    ref.read(selectedCategoriesProvider.notifier).setAll(_tempCategories);
    ref.read(selectedStatusFiltersProvider.notifier).setAll(_tempStatuses);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryAccent =
        isDark ? const Color(0xFF38BDF8) : AppColors.primaryBlue;
    final surfaceColor = isDark ? AppColors.darkSurface : AppColors.surface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.cardBorder;
    final titleColor = isDark ? AppColors.darkTextPrimary : AppColors.textDark;
    final mutedColor =
        isDark ? AppColors.darkTextSecondary : AppColors.textGrey;

    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle + Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.tune_rounded, color: primaryAccent, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Filter & Urutkan',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: titleColor,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        icon: Icon(Icons.close_rounded, color: mutedColor),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: borderColor),

            // Scrollable Sections
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeader(
                      title: 'Urutkan',
                      subtitle: 'Pilih satu urutan tampilan nota',
                      titleColor: titleColor,
                      subtitleColor: mutedColor,
                    ),
                    const SizedBox(height: 8),
                    ...ReceiptSortOption.values.map(
                      (option) => _buildSortOptionTile(
                        option: option,
                        isSelected: _tempSort == option,
                        accentColor: primaryAccent,
                        titleColor: titleColor,
                        mutedColor: mutedColor,
                        borderColor: borderColor,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _buildSectionHeader(
                      title: 'Kategori Barang',
                      subtitle: 'Kosongkan untuk menampilkan semua kategori',
                      titleColor: titleColor,
                      subtitleColor: mutedColor,
                    ),
                    const SizedBox(height: 8),
                    ...Category.values.map(
                      (category) => _buildCheckboxRow(
                        label: category.label,
                        isChecked: _tempCategories.contains(category),
                        accentColor: primaryAccent,
                        titleColor: titleColor,
                        borderColor: borderColor,
                        isDark: isDark,
                        onTap: () => _toggleCategory(category),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _buildSectionHeader(
                      title: 'Status Garansi',
                      subtitle: 'Kosongkan untuk menampilkan semua status',
                      titleColor: titleColor,
                      subtitleColor: mutedColor,
                    ),
                    const SizedBox(height: 8),
                    ..._statusOptions.map(
                      (item) => _buildCheckboxRow(
                        label: item.$2,
                        leadingDotColor: item.$3,
                        isChecked: _tempStatuses.contains(item.$1),
                        accentColor: item.$3,
                        titleColor: titleColor,
                        borderColor: borderColor,
                        isDark: isDark,
                        onTap: () => _toggleStatus(item.$1),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Divider(height: 1, color: borderColor),

            // Bottom Action Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  OutlinedButton(
                    onPressed: _handleReset,
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          isDark ? AppColors.darkTextPrimary : AppColors.textBody,
                      side: BorderSide(color: borderColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Reset',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _handleApply,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Terapkan',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
    required Color titleColor,
    required Color subtitleColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: subtitleColor,
          ),
        ),
      ],
    );
  }

  Widget _buildSortOptionTile({
    required ReceiptSortOption option,
    required bool isSelected,
    required Color accentColor,
    required Color titleColor,
    required Color mutedColor,
    required Color borderColor,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        selected: isSelected,
        button: true,
        label: 'Urutkan berdasarkan ${option.label}',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _tempSort = option),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? accentColor.withValues(alpha: isDark ? 0.16 : 0.08)
                    : (isDark
                        ? AppColors.darkBackground.withValues(alpha: 0.4)
                        : AppColors.background),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? accentColor : borderColor,
                  width: isSelected ? 1.3 : 0.8,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    option.icon,
                    size: 18,
                    color: isSelected ? accentColor : mutedColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      option.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? accentColor : titleColor,
                      ),
                    ),
                  ),
                  Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 20,
                    color: isSelected ? accentColor : mutedColor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCheckboxRow({
    required String label,
    required bool isChecked,
    required Color accentColor,
    required Color titleColor,
    required Color borderColor,
    required bool isDark,
    required VoidCallback onTap,
    Color? leadingDotColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        checked: isChecked,
        button: true,
        label: 'Filter $label',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: isChecked
                    ? accentColor.withValues(alpha: isDark ? 0.16 : 0.08)
                    : (isDark
                        ? AppColors.darkBackground.withValues(alpha: 0.4)
                        : AppColors.background),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isChecked ? accentColor : borderColor,
                  width: isChecked ? 1.3 : 0.8,
                ),
              ),
              child: Row(
                children: [
                  if (leadingDotColor != null) ...[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: leadingDotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            isChecked ? FontWeight.w700 : FontWeight.w500,
                        color: titleColor,
                      ),
                    ),
                  ),
                  Checkbox(
                    value: isChecked,
                    onChanged: (_) => onTap(),
                    activeColor: accentColor,
                    checkColor:
                        ThemeData.estimateBrightnessForColor(accentColor) ==
                                Brightness.light
                            ? Colors.black
                            : Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
