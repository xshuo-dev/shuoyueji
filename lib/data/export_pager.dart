import 'package:flutter/foundation.dart';

/// One page of server rows, as returned by the REST range query.
@immutable
class ExportPage<T> {
  const ExportPage({required this.items, required this.hasMore});

  final List<T> items;
  final bool hasMore;
}

/// Fetches one page. `offset`/`limit` mirror PostgREST `range()` semantics.
typedef ExportPageFetcher<T> =
    Future<ExportPage<T>> Function({required int limit, required int offset});

/// Why a paged read stopped before reaching the end of the table.
enum ExportPagingStop {
  /// The server said there is nothing more to read.
  end,

  /// The read hit [ExportPager.maxPages] (a safety valve, not an error).
  maxPages,

  /// The server kept returning rows we already had; the table is shifting
  /// under us (someone is writing while we page).
  noProgress,

  /// A request threw (network, timeout, RLS denial).
  failure,
}

/// Everything one table yielded, plus the evidence needed to tell the user
/// whether it is *all* of it.
@immutable
class PagedFetch<T> {
  const PagedFetch({
    required this.items,
    required this.pages,
    required this.stop,
    required this.duplicates,
    this.failure,
  });

  final List<T> items;
  final int pages;
  final ExportPagingStop stop;

  /// Rows the server returned more than once while we paged (counted, deduped).
  final int duplicates;
  final Object? failure;

  /// True only when the read reached the real end of the table.
  bool get complete => stop == ExportPagingStop.end;

  int get count => items.length;
}

/// Pages through a table until the server runs out of rows.
///
/// The 0.6.0 export asked for `limit: 200, offset: 0` exactly once, which
/// silently dropped everything past the first 200 rows. This helper is the
/// fix: it keeps asking until it sees a short page, dedupes by id (so a row
/// that shifts between pages cannot be exported twice) and reports a stop
/// reason so the caller can refuse to claim success on a partial read.
class ExportPager {
  const ExportPager._();

  static const int defaultPageSize = 200;

  /// 200 pages x 200 rows = 40,000 rows per table. Far beyond what two people
  /// can write, but finite so a misbehaving server cannot loop forever.
  static const int defaultMaxPages = 200;

  static Future<PagedFetch<T>> fetchAll<T>({
    required ExportPageFetcher<T> fetch,
    required String Function(T) idOf,
    int pageSize = defaultPageSize,
    int maxPages = defaultMaxPages,
  }) async {
    final items = <T>[];
    final seen = <String>{};
    var pages = 0;
    var duplicates = 0;
    var offset = 0;
    var emptyPages = 0;

    while (pages < maxPages) {
      ExportPage<T> page;
      try {
        page = await fetch(limit: pageSize, offset: offset);
      } catch (error) {
        return PagedFetch<T>(
          items: List<T>.unmodifiable(items),
          pages: pages,
          stop: ExportPagingStop.failure,
          duplicates: duplicates,
          failure: error,
        );
      }
      pages += 1;

      var added = 0;
      for (final row in page.items) {
        if (seen.add(idOf(row))) {
          items.add(row);
          added += 1;
        } else {
          duplicates += 1;
        }
      }

      if (!page.hasMore) {
        return PagedFetch<T>(
          items: List<T>.unmodifiable(items),
          pages: pages,
          stop: ExportPagingStop.end,
          duplicates: duplicates,
        );
      }
      if (page.items.isEmpty) {
        // hasMore without rows: treat as the end instead of spinning.
        emptyPages += 1;
        if (emptyPages >= 2) {
          return PagedFetch<T>(
            items: List<T>.unmodifiable(items),
            pages: pages,
            stop: ExportPagingStop.end,
            duplicates: duplicates,
          );
        }
      }
      if (added == 0 && page.items.isNotEmpty) {
        return PagedFetch<T>(
          items: List<T>.unmodifiable(items),
          pages: pages,
          stop: ExportPagingStop.noProgress,
          duplicates: duplicates,
        );
      }

      offset += page.items.isEmpty ? pageSize : page.items.length;
    }

    return PagedFetch<T>(
      items: List<T>.unmodifiable(items),
      pages: pages,
      stop: ExportPagingStop.maxPages,
      duplicates: duplicates,
    );
  }
}
