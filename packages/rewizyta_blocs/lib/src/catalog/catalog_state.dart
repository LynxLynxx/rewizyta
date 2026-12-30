import 'package:equatable/equatable.dart';
import 'package:rewizyta_blocs/src/common/list_status.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The catalogue editor: the trades, each with its service types.
final class const CatalogState({
  final ListStatus status = ListStatus.loading,
  final List<CatalogTradeViewModel> trades = const [],
}) with Equatable {
  bool get isEmpty => status == ListStatus.ready && trades.isEmpty;

  @override
  List<Object?> get props => [status, trades];
}

enum CatalogSignal() {
  /// The missing defaults were copied back; the page says so.
  defaultsRestored,
}
