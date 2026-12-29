import 'package:equatable/equatable.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

final class const ContactsImportState({
  final bool isLoading = true,
  final bool isDenied = false,
  final bool isFailed = false,
  final bool isSaving = false,
  final List<ContactsImportRowViewModel> rows = const [],

  /// Phones (E.164) of the ticked rows.
  final Set<String> selected = const {},
}) with Equatable {
  ContactsImportState copyWith({
    bool? isLoading,
    bool? isDenied,
    bool? isFailed,
    bool? isSaving,
    List<ContactsImportRowViewModel>? rows,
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
