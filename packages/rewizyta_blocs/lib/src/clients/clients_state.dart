import 'package:equatable/equatable.dart';
import 'package:rewizyta_blocs/src/common/list_status.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Single-class shape: the list, the search query and the read status are
/// needed at once.
final class const ClientsState({
  final List<ClientListItemViewModel> items = const [],
  final String query = '',
  final ListStatus status = ListStatus.loading,
}) with Equatable {
  /// No clients at all, as opposed to a search that matches nobody.
  bool get isEmpty => status == ListStatus.ready && items.isEmpty;

  List<ClientListItemViewModel> get visibleItems => matching(items, query);

  /// The search behind [visibleItems], for a widget that selects the two
  /// inputs: the getter's new list per call would always differ.
  static List<ClientListItemViewModel> matching(
    List<ClientListItemViewModel> items,
    String query,
  ) => query.trim().isEmpty ? items : items.where((item) => item.matches(query)).toList();

  ClientsState copyWith({List<ClientListItemViewModel>? items, String? query, ListStatus? status}) {
    return ClientsState(
      items: items ?? this.items,
      query: query ?? this.query,
      status: status ?? this.status,
    );
  }

  @override
  List<Object?> get props => [items, query, status];

  @override
  String toString() => 'ClientsState(items: ${items.length}, query: $query, status: $status)';
}
