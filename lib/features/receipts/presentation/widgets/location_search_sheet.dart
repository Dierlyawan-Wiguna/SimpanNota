import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../../../../core/constants/app_colors.dart';

class LocationSearchResult {
  final String title;
  final String fullAddress;

  const LocationSearchResult({required this.title, required this.fullAddress});
}

class LocationSearchSheet extends StatefulWidget {
  final String? initialQuery;

  const LocationSearchSheet({super.key, this.initialQuery});

  static Future<String?> show(BuildContext context, {String? initialQuery}) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => LocationSearchSheet(initialQuery: initialQuery),
    );
  }

  @override
  State<LocationSearchSheet> createState() => _LocationSearchSheetState();
}

class _LocationSearchSheetState extends State<LocationSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  bool _isLoading = false;
  bool _isLocatingGps = false;
  String? _errorMessage;
  String? _fallbackNotice;
  List<LocationSearchResult> _results = [];
  List<String> _suggestedChips = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.trim().isNotEmpty) {
      final cleanInit = _cleanInitialQuery(widget.initialQuery!.trim());
      _searchController.text = cleanInit;
      _updateSuggestedChips(cleanInit);
      _performSmartSearch(cleanInit);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Membersihkan query awal jika berasal dari format gabungan "NamaToko (Alamat)"
  String _cleanInitialQuery(String raw) {
    final match = RegExp(r'\((.*?)\)').firstMatch(raw);
    if (match != null) {
      final inside = match.group(1)?.trim();
      if (inside != null && inside.isNotEmpty) {
        return inside;
      }
    }
    return raw;
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      ++_searchRequestId;
      setState(() {
        _isLoading = false;
        _errorMessage = null;
        _fallbackNotice = null;
        _results = [];
        _suggestedChips = [];
      });
      return;
    }

    _updateSuggestedChips(trimmed);

    _debounce = Timer(const Duration(milliseconds: 500), () {
      _performSmartSearch(trimmed);
    });
  }

  /// Ekstraksi kata kunci yang berguna untuk dijadikan chip pencarian cepat
  void _updateSuggestedChips(String query) {
    final chips = <String>[];

    // Bersihkan tanda kurung
    final cleaned = query.replaceAll(RegExp(r'[\(\)]'), ' ');

    // Ambil bagian-bagian yang dipisahkan koma atau titik
    final parts = cleaned
        .split(RegExp(r'[,;]'))
        .map((p) => p.trim())
        .where((p) => p.length >= 3)
        .toList();
    for (final p in parts) {
      // Hapus noise seperti lantai, blok, no
      final cleanPart = p
          .replaceAll(
            RegExp(
              r'\b(lantai|lt|blok|kav|unit|no|nomor|rt|rw)\b\.?\s*[\w\d\-\/\.]*',
              caseSensitive: false,
            ),
            ' ',
          )
          .replaceAll(RegExp(r'\b\d{5}\b'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (cleanPart.length >= 3 &&
          !chips.any((c) => c.toLowerCase() == cleanPart.toLowerCase()) &&
          cleanPart.toLowerCase() != query.toLowerCase()) {
        chips.add(cleanPart);
      }
    }

    setState(() {
      _suggestedChips = chips.take(4).toList();
    });
  }

  /// Membersihkan query untuk OpenStreetMap Nominatim
  String _cleanForOsm(String input) {
    return input
        .replaceAll(RegExp(r'[\(\)]'), ' ')
        .replaceAll(
          RegExp(
            r'\b(lantai|lt|blok|kav|unit|no|nomor)\b\.?\s*[\w\d\-\/\.]*',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\b(rt|rw)\b\.?\s*\d+', caseSensitive: false), ' ')
        .replaceAll(
          RegExp(r'\b\d{5}\b'),
          ' ',
        ) // Hilangkan kode pos jika ada kata lain
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Memanggil API OpenStreetMap Nominatim
  Future<List<LocationSearchResult>> _queryNominatim(String q) async {
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(q)}&format=json&addressdetails=1&limit=8&countrycodes=id',
    );

    final response = await http
        .get(
          url,
          headers: {
            'User-Agent':
                'SimpanNotaApp/1.0 (contact: support@simpannota.local)',
            'Accept-Language': 'id',
          },
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is! List<dynamic>) return [];
      final list = <LocationSearchResult>[];

      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        final displayName = item['display_name'] as String? ?? '';
        final name = (item['name'] as String?)?.trim();

        final parts = displayName.split(',').map((e) => e.trim()).toList();
        final title = (name != null && name.isNotEmpty)
            ? name
            : (parts.isNotEmpty ? parts.first : q);

        list.add(LocationSearchResult(title: title, fullAddress: displayName));
      }
      return list;
    }
    return [];
  }

  int _searchRequestId = 0;

  /// Pencarian pintar bertahap (Multi-tier Smart Search):
  /// 1. Coba cari query yang diketik user
  /// 2. Jika 0 hasil, coba bersihkan noise (lantai/blok/kodepos/kurung)
  /// 3. Jika masih 0 hasil, coba cari nama gedung/mall atau nama jalan utama
  Future<void> _performSmartSearch(String query) async {
    final requestId = ++_searchRequestId;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _fallbackNotice = null;
    });

    try {
      // Tahap 1: Pencarian langsung
      List<LocationSearchResult> items = await _queryNominatim(query);
      if (!mounted || requestId != _searchRequestId) return;

      // Tahap 2: Jika kosong, coba query yang sudah dibersihkan dari noise detail
      if (items.isEmpty) {
        final cleanedQuery = _cleanForOsm(query);
        if (cleanedQuery.isNotEmpty &&
            cleanedQuery.toLowerCase() != query.toLowerCase()) {
          items = await _queryNominatim(cleanedQuery);
          if (!mounted || requestId != _searchRequestId) return;
          if (items.isNotEmpty) {
            setState(() {
              _fallbackNotice = 'Menampilkan hasil untuk area: "$cleanedQuery"';
            });
          }
        }
      }

      // Tahap 3: Jika masih kosong, coba cari per segmen (misal: "ITC BSD")
      if (items.isEmpty) {
        final parts = query
            .split(RegExp(r'[,;]'))
            .map((e) => e.trim())
            .where((e) => e.length >= 3)
            .toList();
        for (final p in parts) {
          final cleanedPart = _cleanForOsm(p);
          if (cleanedPart.length >= 3 &&
              cleanedPart.toLowerCase() != query.toLowerCase()) {
            final partResults = await _queryNominatim(cleanedPart);
            if (!mounted || requestId != _searchRequestId) return;
            if (partResults.isNotEmpty) {
              items = partResults;
              setState(() {
                _fallbackNotice = 'Menampilkan hasil pencarian: "$cleanedPart"';
              });
              break;
            }
          }
        }
      }

      if (mounted && requestId == _searchRequestId) {
        setState(() {
          _isLoading = false;
          _results = items;
        });
      }
    } catch (e) {
      if (mounted && requestId == _searchRequestId) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Periksa koneksi internet Anda untuk mencari lokasi.';
        });
      }
    }
  }

  Future<void> _useCurrentGpsLocation() async {
    setState(() {
      _isLocatingGps = true;
      _errorMessage = null;
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isLocatingGps = false;
            _errorMessage =
                'Layanan lokasi/GPS di HP belum aktif. Mohon aktifkan GPS.';
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isLocatingGps = false;
              _errorMessage = 'Izin akses lokasi ditolak oleh pengguna.';
            });
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _isLocatingGps = false;
            _errorMessage = 'Izin lokasi ditolak permanen. Silakan aktifkan via Pengaturan HP.';
          });
        }
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      try {
        final reverseUrl = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?lat=${position.latitude}&lon=${position.longitude}&format=json&addressdetails=1',
        );

        final response = await http
            .get(
              reverseUrl,
              headers: {
                'User-Agent':
                    'SimpanNotaApp/1.0 (contact: support@simpannota.local)',
                'Accept-Language': 'id',
              },
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data is Map<String, dynamic>) {
            final displayName = data['display_name'] as String?;
            if (displayName != null && displayName.isNotEmpty) {
              if (mounted) {
                Navigator.pop(context, displayName);
                return;
              }
            }
          }
        }
      } catch (_) {
        // Fallback ke koordinat GPS jika reverse geocoding gagal saat offline
      }

      if (mounted) {
        final fallbackAddr =
            'Lokasi GPS (${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)})';
        Navigator.pop(context, fallbackAddr);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLocatingGps = false;
          _errorMessage = 'Gagal mendeteksi lokasi GPS. Pastikan sinyal GPS/jaringan aktif lalu coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final accentColor = isDark
        ? const Color(0xFF38BDF8)
        : AppColors.primaryBlue;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkBorder : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF334155)
                        : AppColors.lightBlue,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.map_rounded,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : AppColors.primaryBlue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cari Lokasi Toko',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : AppColors.textDark,
                        ),
                      ),
                      Text(
                        'Cari nama toko, mall, atau alamat jalan',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : AppColors.textGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : AppColors.textGrey,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          Divider(height: 1, color: isDark ? AppColors.darkBorder : null),

          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Input Pencarian
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                    child: TextField(
                      controller: _searchController,
                      autofocus: false,
                      style: TextStyle(
                        color: isDark ? Colors.white : AppColors.textDark,
                        fontSize: 14,
                      ),
                      textInputAction: TextInputAction.search,
                      onChanged: _onSearchChanged,
                      onSubmitted: (val) {
                        if (val.trim().isNotEmpty) {
                          _performSmartSearch(val.trim());
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Ketik nama toko, mall, atau jalan...',
                        hintStyle: TextStyle(
                          color: isDark
                              ? AppColors.darkTextMuted
                              : AppColors.textMuted,
                          fontSize: 14,
                        ),
                        prefixIcon: Icon(
                          Icons.search,
                          color: isDark
                              ? const Color(0xFF38BDF8)
                              : AppColors.primaryBlue,
                        ),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.clear,
                                  size: 20,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : null,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : AppColors.background,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 16,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: isDark
                                ? AppColors.darkBorder
                                : AppColors.cardBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: isDark
                                ? AppColors.darkBorder
                                : AppColors.cardBorder,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : AppColors.primaryBlue,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Chip Saran Pencarian Cepat (jika ada beberapa kata kunci)
                  if (_suggestedChips.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 2,
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Text(
                              'Saran: ',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : AppColors.textGrey,
                              ),
                            ),
                            ..._suggestedChips.map((chipText) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: isDark
                                      ? const Color(0xFF0F2B48)
                                      : AppColors.lightBlue.withValues(
                                          alpha: 0.5,
                                        ),
                                  side: BorderSide(
                                    color: isDark
                                        ? const Color(0xFF1E4976)
                                        : Colors.transparent,
                                  ),
                                  label: Text(
                                    chipText,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: accentColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  onPressed: () {
                                    _searchController.text = chipText;
                                    _performSmartSearch(chipText);
                                  },
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),

                  // Tombol GPS "Gunakan Posisi Saya Saat Ini"
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Material(
                      color: isDark
                          ? const Color(0xFF1E3A5F).withValues(alpha: 0.5)
                          : AppColors.lightBlue.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _isLocatingGps ? null : _useCurrentGpsLocation,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              _isLocatingGps
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      Icons.my_location_rounded,
                                      color: isDark
                                          ? const Color(0xFF38BDF8)
                                          : AppColors.primaryBlue,
                                      size: 18,
                                    ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isLocatingGps
                                          ? 'Mendeteksi alamat dari GPS...'
                                          : 'Gunakan Posisi Saya Saat Ini (GPS)',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? const Color(0xFF38BDF8)
                                            : AppColors.primaryBlue,
                                      ),
                                    ),
                                    Text(
                                      'Otomatis mengisi alamat toko tempat Anda berada',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? const Color(0xFF94A3B8)
                                            : AppColors.textGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_ios,
                                size: 12,
                                color: isDark
                                    ? const Color(0xFF38BDF8)
                                    : AppColors.primaryBlue,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Banner Notifikasi Fallback / Alternatif Pencarian
                  if (_fallbackNotice != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF422006)
                              : Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF92400E)
                                : Colors.amber.shade200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: isDark
                                  ? Colors.amber.shade300
                                  : Colors.amber.shade900,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _fallbackNotice!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.amber.shade100
                                      : Colors.amber.shade900,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Pesan Error jika ada
                  if (_errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF450A0A)
                              : Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF7F1D1D)
                                : Colors.red.shade200,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 16,
                              color: isDark
                                  ? const Color(0xFFFCA5A5)
                                  : Colors.red.shade700,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? const Color(0xFFFCA5A5)
                                      : Colors.red.shade800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Area Hasil Pencarian (Scrollable & Keyboard-Safe)
                  if (_isLoading)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CircularProgressIndicator(strokeWidth: 2.5),
                            const SizedBox(height: 12),
                            Text(
                              'Mencari lokasi toko...',
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : AppColors.textGrey,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_results.isNotEmpty)
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      itemCount:
                          _results.length +
                          1, // +1 untuk opsi manual di paling bawah
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        if (index < _results.length) {
                          final item = _results[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                    : AppColors.background,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.location_on_outlined,
                                color: isDark
                                    ? const Color(0xFF38BDF8)
                                    : AppColors.primaryBlue,
                                size: 20,
                              ),
                            ),
                            title: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : AppColors.textDark,
                              ),
                            ),
                            subtitle: Text(
                              item.fullAddress,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : AppColors.textGrey,
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(context, item.fullAddress);
                            },
                          );
                        } else {
                          // Opsi manual selalu tersedia di akhir daftar
                          final currentText = _searchController.text.trim();
                          if (currentText.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(context, currentText);
                              },
                              icon: const Icon(Icons.check, size: 16),
                              label: Text(
                                'Gunakan teks "$currentText"',
                                overflow: TextOverflow.ellipsis,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: accentColor,
                                side: BorderSide(color: accentColor),
                              ),
                            ),
                          );
                        }
                      },
                    )
                  else if (_searchController.text.trim().isNotEmpty &&
                      !_isLoading)
                    // State saat tidak ditemukan hasil pencarian di OpenStreetMap
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF422006)
                                  : Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF92400E)
                                    : Colors.amber.shade300,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 32,
                                  color: isDark
                                      ? Colors.amber.shade300
                                      : Colors.amber.shade900,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Alamat Tidak Ditemukan di Peta',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: isDark
                                              ? Colors.amber.shade200
                                              : Colors.amber.shade900,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Lokasi "${_searchController.text.trim()}" belum terdaftar di OpenStreetMap. Anda dapat mengetik alamat lengkapnya secara manual pada form nota.',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.amber.shade100
                                              : Colors.amber.shade900,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                // Tutup modal dan kirim sinyal isi manual
                                Navigator.pop(
                                  context,
                                  'MANUAL_INPUT:${_searchController.text.trim()}',
                                );
                              },
                              icon: const Icon(
                                Icons.edit_note_rounded,
                                size: 20,
                              ),
                              label: const Text(
                                'Isi Manual di Form Nota',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBlue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : AppColors.background,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.lightbulb_outline,
                                  size: 16,
                                  color: accentColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Tips: Coba cari nama mall/gedung (misal: "ITC BSD") atau nama jalan utama.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? const Color(0xFF94A3B8)
                                          : AppColors.textGrey,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 44,
                            color: isDark
                                ? const Color(0xFF475569)
                                : AppColors.textGrey,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Ketik nama toko, mall, atau jalan untuk mencari alamat',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : AppColors.textGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
