import Flutter
import UIKit

/// 도로스 iOS 플러그인. iOS 는 기기 시간대를 바꿀 수 없어 항상 안내(Guide) 모드다.
/// - HostDeviceApi: 기기 시간대 읽기 + 설정 앱 열기
/// - ShipBridgeApi: M4 잔여 이행용. 설정 원본은 Dart(shared_preferences)라 여기서는
///   M3 스텁이 남긴 UserDefaults 값 1회 읽기·미러, 기기 정보, 진단 로그만 맡는다
/// - CrewControlApi: 등록하지 않음 (Android crew 전용)
public class DorosPlatformPlugin: NSObject, FlutterPlugin {
  private static var hostApi: HostDeviceApiImpl?
  private static var shipApi: ShipBridgeApiImpl?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let host = HostDeviceApiImpl()
    let ship = ShipBridgeApiImpl()
    hostApi = host
    shipApi = ship
    HostDeviceApiSetup.setUp(binaryMessenger: messenger, api: host)
    ShipBridgeApiSetup.setUp(binaryMessenger: messenger, api: ship)
  }
}

// MARK: - HostDeviceApi

final class HostDeviceApiImpl: HostDeviceApi {
  func capabilities() throws -> CapabilitiesDto {
    return CapabilitiesDto(deviceTzControl: false, platform: "ios", flavor: "ios")
  }

  func currentDeviceTz() throws -> DeviceTzDto {
    let tz = TimeZone.current
    return DeviceTzDto(
      zoneId: tz.identifier,
      offsetMinutes: Int64(tz.secondsFromGMT() / 60),
      autoTimeZone: nil
    )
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
  private static let maxLogLines = 400

  /// M3 iOS 스텁이 쓰던 키 (Dart prefs 이전의 원본)
  private enum Key {
    static let offset = "doros.offset_min"
    static let ddayTitle = "doros.dday_title"
    static let ddayDate = "doros.dday_date"
    static let opacity = "doros.widget_opacity"
    static let sync = "doros.sync"
    static let log = "doros.log"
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

  func getLog() throws -> String {
    return defaults.string(forKey: Key.log) ?? ""
  }

  func clearLog() throws {
    defaults.removeObject(forKey: Key.log)
  }

  func appendLog(lines: [String]) throws {
    if lines.isEmpty { return }
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "MM-dd HH:mm:ss"
    let prev = (defaults.string(forKey: Key.log) ?? "")
      .split(separator: "\n", omittingEmptySubsequences: true)
      .map(String.init)
    let merged = (prev + ["─── \(fmt.string(from: Date())) ───"] + lines).suffix(Self.maxLogLines)
    defaults.set(merged.joined(separator: "\n"), forKey: Key.log)
  }

  func reportError(message: String, stack: String?) throws {
    NSLog("[doros] %@", message)
  }

  private func deviceInfo() -> DeviceInfoDto {
    let device = UIDevice.current
    return DeviceInfoDto(
      sdk: 0,
      release: device.systemVersion,
      device: device.model,
      sentryEnabled: false,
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
