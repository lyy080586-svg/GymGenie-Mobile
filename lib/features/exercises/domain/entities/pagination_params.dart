/// GymGenie — Pagination Parameters
///
/// Value object encapsulating pagination state for paginated queries.
/// Used by repository interfaces and use cases to request specific
/// pages of data without leaking implementation details.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/core/constants/app_constants.dart';

/// Encapsulates pagination parameters for list queries.
///
/// ```dart
/// final params = PaginationParams(page: 0); // first page
/// final next  = params.next;                // page: 1
/// ```
class PaginationParams extends Equatable {
  const PaginationParams({
    this.page = 0,
    this.pageSize = AppConstants.pageSize,
  });

  /// Zero-based page index.
  final int page;

  /// Number of items per page.
  final int pageSize;

  /// The offset to pass to the database query.
  /// For page 0 with pageSize 20 → offset 0.
  /// For page 1 with pageSize 20 → offset 20.
  int get offset => page * pageSize;

  /// The start index for Supabase `.range()` (inclusive).
  int get rangeStart => offset;

  /// The end index for Supabase `.range()` (inclusive).
  /// For pageSize 20, page 0 → range(0, 19).
  int get rangeEnd => offset + pageSize - 1;

  /// Returns params for the next page.
  PaginationParams get next => PaginationParams(
        page: page + 1,
        pageSize: pageSize,
      );

  /// Whether this is the first page.
  bool get isFirstPage => page == 0;

  @override
  List<Object?> get props => [page, pageSize];

  @override
  String toString() =>
      'PaginationParams(page: $page, pageSize: $pageSize, range: $rangeStart-$rangeEnd)';
}
