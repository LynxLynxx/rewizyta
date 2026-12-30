import 'package:equatable/equatable.dart';

/// [count] contacts were added as clients.
final class const ContactsImported({required final int count}) with Equatable {
  @override
  List<Object?> get props => [count];
}
