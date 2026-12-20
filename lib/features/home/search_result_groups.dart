import 'package:flutter/material.dart';

import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../search/bloc/search_state.dart' show SourceResultGroup;

/// UR7 — grup/tab hasil Pencarian per jenis media (anime/film/manga/novel)
/// + keyboard tidak menutup hasil.
///
/// Anti-duplikat: tab ekosistem (All/Hutatsu/CloudStream/Aniyomi/…) dan
/// pill per sumber sudah ada; filter konten di sheet hanya membedakan
/// anime vs Movies & Series dan terkubur di sheet. Yang belum ada adalah
/// pengelompokan hasil yang SUDAH termuat per [ProviderType] — persis
/// empat jenis UR7 — terlihat sekilas di atas hasil.
///
/// Semua fungsi di sini murni tampilan atas hasil termuat: nol query
/// baru, nol fetch, dan hitungan diambil dari grup yang sudah lolos
/// filter ekosistem/sumber/konten/audio/genre/status di
/// `SearchState.sortedVisibleGroups`, jadi tab ini tidak pernah bisa
/// menampilkan judul yang filter lain sudah singkirkan.

/// Urutan tab kanonis UR7: anime, film, manga, novel.
const List<ProviderType> searchResultKindOrder = [
  ProviderType.anime,
  ProviderType.movie,
  ProviderType.manga,
  ProviderType.novel,
];

/// Jumlah hasil per jenis, hanya jenis yang benar-benar ada, dalam
/// [searchResultKindOrder] (urutan sisip map = urutan tab).
Map<ProviderType, int> searchResultKindCounts(
  Iterable<SourceResultGroup> groups,
) {
  final raw = <ProviderType, int>{};
  for (final group in groups) {
    for (final item in group.items) {
      raw[item.type] = (raw[item.type] ?? 0) + 1;
    }
  }
  return {
    for (final kind in searchResultKindOrder)
      if ((raw[kind] ?? 0) > 0) kind: raw[kind]!,
  };
}

/// Tab jenis hanya layak tampil bila hasil memang campuran: satu jenis
/// saja berarti tab tidak menyaring apa pun dan hanya makan tinggi
/// layar (mode manga/novel/anime murni tetap seperti sebelumnya).
bool searchKindTabsVisible(Map<ProviderType, int> counts) =>
    counts.values.where((count) => count > 0).length >= 2;

/// Jenis terpilih yang benar-benar berlaku. Pilihan lama yang jenisnya
/// sudah tidak ada di hasil sekarang (query/filter/pill sumber berubah)
/// jatuh kembali ke Semua (`null`) — tidak pernah layar kosong karena
/// tab basi. Satu jenis saja juga Semua: tabnya disembunyikan, jadi
/// tidak ada pilihan tersembunyi yang menyaring diam-diam.
ProviderType? effectiveSearchResultKind(
  ProviderType? selected,
  Map<ProviderType, int> counts,
) {
  if (selected == null) return null;
  if (!searchKindTabsVisible(counts)) return null;
  return (counts[selected] ?? 0) > 0 ? selected : null;
}

/// Grup hasil disaring ke satu jenis; urutan grup, urutan item, dan
/// metadata grup (nama sumber, arrival, addon) dipertahankan persis.
/// `null` = Semua, daftar dikembalikan apa adanya.
List<SourceResultGroup> filterSearchGroupsByKind(
  List<SourceResultGroup> groups,
  ProviderType? kind,
) {
  if (kind == null) return groups;
  return [
    for (final group in groups)
      if (group.items.any((item) => item.type == kind))
        group.withItems([
          for (final item in group.items)
            if (item.type == kind) item,
        ]),
  ];
}

/// Pasangan [filterSearchGroupsByKind] untuk grid datar satu sumber.
List<MediaItem> filterSearchItemsByKind(
  List<MediaItem> items,
  ProviderType? kind,
) {
  if (kind == null) return items;
  return [
    for (final item in items)
      if (item.type == kind) item,
  ];
}

/// Chrome sekunder Pencarian (baris sumber, chip filter aktif, pill per
/// sumber) dilipat selama keyboard terbuka DI ATAS hasil: baris-baris
/// itu yang membuat area hasil menyusut jadi celah di layar pendek.
/// Fokus field dipakai sebagai proksi keyboard — nol rebuild per frame
/// animasi keyboard (beda `viewInsets`), dan lipatan hanya saat hasil
/// tampil, jadi saat idle/mengetik saran scope tetap terbaca seperti
/// sebelumnya. Submit/drag hasil melepas fokus dan chrome kembali.
bool searchChromeCompact({
  required bool fieldFocused,
  required bool showingResults,
}) => fieldFocused && showingResults;

/// Baris tab Semua + jenis yang ada, dengan hitungan per tab. Label
/// disuplai pemanggil dari l10n; widget ini tidak tahu bahasa.
class SearchResultKindTabs extends StatelessWidget {
  const SearchResultKindTabs({
    super.key,
    required this.counts,
    required this.selected,
    required this.onSelected,
    required this.labelFor,
  });

  final Map<ProviderType, int> counts;

  /// `null` = Semua.
  final ProviderType? selected;
  final ValueChanged<ProviderType?> onSelected;
  final String Function(ProviderType? kind) labelFor;

  @override
  Widget build(BuildContext context) {
    if (!searchKindTabsVisible(counts)) return const SizedBox.shrink();
    final total = counts.values.fold(0, (sum, count) => sum + count);
    final kinds = [
      for (final kind in searchResultKindOrder)
        if ((counts[kind] ?? 0) > 0) kind,
    ];
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _tab(null, total),
          for (final kind in kinds) ...[
            const SizedBox(width: 8),
            _tab(kind, counts[kind]!),
          ],
        ],
      ),
    );
  }

  Widget _tab(ProviderType? kind, int count) {
    final isSelected = selected == kind;
    final label = '${labelFor(kind)} · $count';
    return Center(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: GestureDetector(
          key: ValueKey('search-kind-tab-${kind?.name ?? 'all'}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelected(kind),
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.accent.withValues(alpha: 0.14)
                  : AppColors.surface,
              border: Border.all(color: AppColors.hairline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              label,
              style: AppText.caption.copyWith(
                fontSize: 12,
                color: isSelected
                    ? AppColors.accent
                    : AppColors.textSecondary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
