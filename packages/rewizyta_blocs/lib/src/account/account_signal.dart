import 'package:equatable/equatable.dart';

/// The export fetched nothing: [count] changes have not reached the server, so
/// the screen asks whether to export without them.
final class const AccountExportHasUnsent({required final int count}) with Equatable {
  @override
  List<Object?> get props => [count];
}
