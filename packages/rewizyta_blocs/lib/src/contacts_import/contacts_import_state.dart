import 'package:equatable/equatable.dart';

final class const ContactsImportState({
  final bool isLoading = true,
  final bool isDenied = false,
  final bool isFailed = false,
  final bool isSaving = false,
  final List<ContactsImportRow> rows = const [],

  /// Phones (E.164) of the ticked rows.
  final Set<String> selected = const {},
}) with Equatable {
  ContactsImportState copyWith({
    bool? isLoading,
    bool? isDenied,
    bool? isFailed,
    bool? isSaving,
    List<ContactsImportRow>? rows,
    Set<String>? selected,
  }) => ContactsImportState(
    isLoading: isLoading ?? this.isLoading,
    isDenied: isDenied ?? this.isDenied,
    isFailed: isFailed ?? this.isFailed,
    isSaving: isSaving ?? this.isSaving,
    rows: rows ?? this.rows,
    selected: selected ?? this.selected,
  );

  @override
  List<Object?> get props => [isLoading, isDenied, isFailed, isSaving, rows, selected];
}

/// A contact that can become a client: it has a name and a valid number.
final class const ContactsImportRow({
  required final String phone,
  required final String name,
  required final bool isInBook,
}) with Equatable {
  @override
  List<Object?> get props => [phone, name, isInBook];
}
