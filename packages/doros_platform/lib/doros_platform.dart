/// Local platform plugin registration marker for Doros.
///
/// Since M3 the plugin exposes typed Pigeon APIs (`pigeons/doros_platform.dart`):
/// - `HostDeviceApi`: every build (Android crew/store, iOS)
/// - `CrewControlApi`: Android `crew` flavor only
/// - `ShipBridgeApi`: M4 leftover bridge (legacy prefs read/mirror, device
///   info, root option, diagnostic log). Settings, offset/D-day orchestration
///   and the home-widget snapshot are owned by Dart since M4.
///
/// The Dart bindings are generated into the app at
/// `lib/platform/pigeon/doros_platform.g.dart`.
library doros_platform;
