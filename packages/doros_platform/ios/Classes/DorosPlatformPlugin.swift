import Flutter
import UIKit

/// 도로스 iOS 플러그인. iOS 는 기기 시간대를 바꿀 수 없어 항상 안내(Guide) 모드다.
/// - HostDeviceApi: 기기 시간대 읽기 + 설정 앱 열기 + 예전 네이티브 로그를 Dart 로 넘기기(drainNativeLog)
/// - ShipBridgeApi: M4 잔여 이행용. 설정 원본은 Dart(shared_preferences)라 여기서는
///   M3 스텁이 남긴 UserDefaults 값 1회 읽기·미러와 기기 정보만 맡는다.
///   진단 로그 원본은 Dart DiagnosticLogRepository (M5)
/// - DeviceEventsApi.deviceTzEvents (M7): NSSystemTimeZoneDidChange · significantTimeChange 때
///   지금 기기 시간대를 보낸다. Dart 가 듣는 동안에만 알림을 구독한다.
/// - DeviceEventsApi.controlStatusEvents · CrewControlApi: 등록하지 않음 (Android crew 전용)
///
/// 엔진마다(앱 · 위젯 백그라운드 엔진) register 가 따로 불리므로 상태는 인스턴스에 둔다.
public class DorosPlatformPlugin: NSObject, FlutterPlugin {
  private let hostApi = HostDeviceApiImpl()
  private let shipApi = ShipBridgeApiImpl()
  private let tzEvents = DeviceTzEventsHandler()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let plugin = DorosPlatformPlugin()
    HostDeviceApiSetup.setUp(binaryMessenger: messenger, api: plugin.hostApi)
    ShipBridgeApiSetup.setUp(binaryMessenger: messenger, api: plugin.shipApi)
    DeviceTzEventsStreamHandler.register(with: messenger, streamHandler: plugin.tzEvents)
    registrar.publish(plugin)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    tzEvents.stop()
  }
}

/// 지금 기기 시간대 (시스템 시간대 캐시를 비운 뒤 읽는다)
func currentDeviceTzDto(reset: Bool = false) -> DeviceTzDto {
  if reset {
    NSTimeZone.resetSystemTimeZone()
  }
  let tz = TimeZone.current
  return DeviceTzDto(
    zoneId: tz.identifier,
    offsetMinutes: Int64(tz.secondsFromGMT() / 60),
    autoTimeZone: nil
  )
}

// MARK: - DeviceEventsApi.deviceTzEvents

/// 시간대가 바뀌면(설정 변경 · 자동 시간대 · 서머타임 전환 · 자정 등 significantTimeChange)
/// 지금 기기 시간대를 보낸다. 같은 값이 연달아 오면 한 번만 보낸다.
final class DeviceTzEventsHandler: DeviceTzEventsStreamHandler {
  private var sink: PigeonEventSink<DeviceTzDto>?
  private var observers: [NSObjectProtocol] = []
  private var last: (String, Int64)?

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<DeviceTzDto>) {
    stop()
    self.sink = sink
    last = nil
    let center = NotificationCenter.default
    let names: [Notification.Name] = [
      .NSSystemTimeZoneDidChange,
      UIApplication.significantTimeChangeNotification,
    ]
    observers = names.map { name in
      center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
        self?.emit(force: note.name == .NSSystemTimeZoneDidChange)
      }
    }
  }

  override func onCancel(withArguments arguments: Any?) {
    stop()
  }

  func stop() {
    let center = NotificationCenter.default
    observers.forEach { center.removeObserver($0) }
    observers = []
    sink = nil
    last = nil
  }

  private func emit(force: Bool) {
    guard let sink = sink else { return }
    let dto = currentDeviceTzDto(reset: true)
    let key = (dto.zoneId, dto.offsetMinutes)
    if !force, let last = last, last == key { return }
    last = key
    sink.success(dto)
  }
}

// MARK: - HostDeviceApi

final class HostDeviceApiImpl: HostDeviceApi {
  func capabilities() throws -> CapabilitiesDto {
    return CapabilitiesDto(deviceTzControl: false, platform: "ios", flavor: "ios")
  }

  func currentDeviceTz() throws -> DeviceTzDto {
    return currentDeviceTzDto(reset: true)
  }

  /// M3 스텁이 UserDefaults 에 남긴 진단 로그를 한 번 넘기고 비운다 (이후 iOS 네이티브는 쓰지 않는다)
  func drainNativeLog() throws -> [String] {
    let defaults = UserDefaults.standard
    let key = "doros.log"
    let lines = (defaults.string(forKey: key) ?? "")
      .split(separator: "\n", omittingEmptySubsequences: true)
      .map(String.init)
    defaults.removeObject(forKey: key)
    return lines
  }

  func openDateSettings() throws {
    // iOS 는 날짜와 시간 화면을 직접 열 수 없어 앱 설정 화면까지만 연다.
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    DispatchQueue.main.async {
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
  }
}

// MARK: - ShipBridgeApi (M4 잔여 이행용)

final class ShipBridgeApiImpl: ShipBridgeApi {
  private let defaults = UserDefaults.standard
  private static let minOffset = -12 * 60
  private static let maxOffset = 14 * 60
  private static let step = 30

  /// M3 iOS 스텁이 쓰던 키 (Dart prefs 이전의 원본)
  private enum Key {
    static let offset = "doros.offset_min"
    static let ddayTitle = "doros.dday_title"
    static let ddayDate = "doros.dday_date"
    static let opacity = "doros.widget_opacity"
    static let sync = "doros.sync"
  }

  func readLegacyPrefs() throws -> LegacyPrefsDto {
    let hasOffset = defaults.object(forKey: Key.offset) != nil
    let offset = hasOffset
      ? Self.clamp(defaults.integer(forKey: Key.offset))
      : Self.clamp(TimeZone.current.secondsFromGMT() / 60)
    let opacity = defaults.object(forKey: Key.opacity) != nil
      ? min(max(defaults.integer(forKey: Key.opacity), 0), 100)
      : 90
    let sync = defaults.object(forKey: Key.sync) == nil ? true : defaults.bool(forKey: Key.sync)
    let date = defaults.string(forKey: Key.ddayDate).flatMap { $0.isEmpty ? nil : $0 }
    return LegacyPrefsDto(
      offsetMinutes: Int64(offset),
      hasOffset: hasOffset,
      ddayTitle: defaults.string(forKey: Key.ddayTitle) ?? "",
      ddayDate: date,
      widgetOpacity: Int64(opacity),
      sync: sync,
      useRoot: false
    )
  }

  func mirrorLegacyPrefs(prefs: LegacyPrefsDto) throws {
    defaults.set(Self.clamp(Int(prefs.offsetMinutes)), forKey: Key.offset)
    defaults.set(min(max(Int(prefs.widgetOpacity), 0), 100), forKey: Key.opacity)
    defaults.set(prefs.sync, forKey: Key.sync)
    if let date = prefs.ddayDate, !date.isEmpty {
      defaults.set(prefs.ddayTitle, forKey: Key.ddayTitle)
      defaults.set(date, forKey: Key.ddayDate)
    } else {
      defaults.removeObject(forKey: Key.ddayTitle)
      defaults.removeObject(forKey: Key.ddayDate)
    }
  }

  func getDeviceInfo() throws -> DeviceInfoDto {
    return deviceInfo()
  }

  func setUseRoot(enabled: Bool, completion: @escaping (Result<DeviceInfoDto, Error>) -> Void) {
    // iOS 에는 루트 경로가 없다.
    completion(.success(deviceInfo()))
  }

  private func deviceInfo() -> DeviceInfoDto {
    let device = UIDevice.current
    return DeviceInfoDto(
      sdk: 0,
      release: device.systemVersion,
      device: device.model,
      useRoot: false,
      rootVerified: nil
    )
  }

  private static func clamp(_ minutes: Int) -> Int {
    let c = min(max(minutes, minOffset), maxOffset)
    return floorDiv(c + step / 2, step) * step
  }

  private static func floorDiv(_ a: Int, _ b: Int) -> Int {
    let q = a / b
    let r = a % b
    return (r != 0 && ((a < 0) != (b < 0))) ? q - 1 : q
  }
}
