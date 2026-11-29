/// Local platform plugin registration marker for Doros.
///
/// Since M3 the plugin exposes typed Pigeon APIs (`pigeons/doros_platform.dart`):
/// - `HostDeviceApi`: every build (Android crew/store, iOS)
/// - `CrewControlApi`: Android `crew` flavor only
/// - `ShipBridgeApi`: transitional (M3) settings/state bridge, removed in M4
///
/// The Dart bindings are generated into the app at
/// `lib/platform/pigeon/doros_platform.g.dart`.
library doros_platform;
