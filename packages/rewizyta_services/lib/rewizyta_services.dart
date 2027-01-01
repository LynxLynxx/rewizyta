/// Domain layer. Cubits inject these services; nothing above this package may
/// touch a repository directly.
///
/// Adapters for third-party SDKs (analytics, reporting, push, contacts,
/// geocoding, the call-screening role) are declared here as interfaces with no-op implementations.
/// Vendor implementations live in the app (apps/mobile/lib/app/integrations/)
/// because they need platform plugins, and are chosen in the DI container
/// from AppConfig.
library;

// The wire shape SyncApi takes, for the app's implementation, which may not
// import the repositories.
export 'package:rewizyta_repositories/rewizyta_repositories.dart' show SyncChanges;

export 'src/account/account_api.dart';
export 'src/account/account_service.dart';
export 'src/account/account_service_impl.dart';
export 'src/account/noop_account_api.dart';
export 'src/analytics/analytics_consent_service.dart';
export 'src/analytics/analytics_consent_service_impl.dart';
export 'src/analytics/analytics_service.dart';
export 'src/analytics/noop_analytics_service.dart';
export 'src/appointment/appointments_service.dart';
export 'src/appointment/appointments_service_impl.dart';
export 'src/auth/auth_api.dart';
export 'src/auth/auth_service.dart';
export 'src/auth/auth_service_impl.dart';
export 'src/auth/noop_auth_api.dart';
export 'src/auth/user_session_observer.dart';
export 'src/auth/user_session_observer_impl.dart';
export 'src/caller_card/caller_card_role_service.dart';
export 'src/caller_card/noop_caller_card_role_service.dart';
export 'src/catalog/catalog_service.dart';
export 'src/catalog/catalog_service_impl.dart';
export 'src/client/clients_service.dart';
export 'src/client/clients_service_impl.dart';
export 'src/contacts/contacts_service.dart';
export 'src/contacts/noop_contacts_service.dart';
export 'src/device/devices_service.dart';
export 'src/device/devices_service_impl.dart';
export 'src/equipment/equipment_service.dart';
export 'src/equipment/equipment_service_impl.dart';
export 'src/geocoding/geocoding_service.dart';
export 'src/geocoding/noop_geocoding_service.dart';
export 'src/planner/day_plan_service.dart';
export 'src/planner/day_plan_service_impl.dart';
export 'src/profile/profile_service.dart';
export 'src/profile/profile_service_impl.dart';
export 'src/push/noop_push_notifications_service.dart';
export 'src/push/push_notifications_service.dart';
export 'src/reminder/reminders_service.dart';
export 'src/reminder/reminders_service_impl.dart';
export 'src/reporting/noop_reporting_service.dart';
export 'src/reporting/reporting_service.dart';
export 'src/sync/noop_sync_api.dart';
export 'src/sync/sync_api.dart';
export 'src/sync/sync_owner_service.dart';
export 'src/sync/sync_owner_service_impl.dart';
export 'src/sync/sync_service.dart';
export 'src/sync/sync_service_impl.dart';
export 'src/sync/sync_status_observer.dart';
export 'src/sync/sync_status_observer_impl.dart';
export 'src/usage/usage_service.dart';
export 'src/usage/usage_service_impl.dart';
export 'src/visit/visits_service.dart';
export 'src/visit/visits_service_impl.dart';
