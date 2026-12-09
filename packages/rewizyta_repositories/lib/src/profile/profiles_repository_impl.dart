import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';
import 'package:rewizyta_repositories/src/database/outbox_writer.dart';
import 'package:rewizyta_repositories/src/profile/dto/profile_dto.dart';
import 'package:rewizyta_repositories/src/profile/profile_row_mapping.dart';
import 'package:rewizyta_repositories/src/profile/profiles_repository.dart';

/// The local database holds one account, so it holds one profile.
final class const ProfilesRepositoryImpl(final AppDatabase _db) implements ProfilesRepository {
  @override
  Stream<Profile?> watch() =>
      (_db.select(_db.profiles)..limit(1)).watchSingleOrNull().map((row) => row?.toDomain());

  @override
  Future<void> upsert(Profile profile) => _db.upsertSynced(
    _db.profiles,
    profile.toCompanion(),
    id: profile.userId,
    isDeleted: profile.deletedAt != null,
    payload: ProfileDto.fromDomain(profile).toJson(),
  );
}
