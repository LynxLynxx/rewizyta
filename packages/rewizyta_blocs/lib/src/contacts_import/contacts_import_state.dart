import 'package:equatable/equatable.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// What the contacts read came to; only [ready] has rows to show.
enum ContactsImportStatus() {
  loading,
  denied,
  failed,
  ready,
}

final class const ContactsImportState({
  final ContactsImportStatus status = ContactsImportStatus.loading,
  final bool isSaving = false,
  final List<ContactsImportRowViewModel> rows = const [],

  /// Phones (E.164) of the ticked rows.
  final Set<String> selected = const {},
}) with Equatable {
  ContactsImportState copyWith({
    ContactsImportStatus? status,
    bool? isSaving,
    List<ContactsImportRowViewModel>? rows,
    Set<String>? selected,
  }) => ContactsImportState(
    status: status ?? this.status,
    isSaving: isSaving ?? this.isSaving,
    rows: rows ?? this.rows,
    selected: selected ?? this.selected,
  );

  @override
  List<Object?> get props => [status, isSaving, rows, selected];
}
