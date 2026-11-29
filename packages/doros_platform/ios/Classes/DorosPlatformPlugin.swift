import Flutter
import UIKit

/// 도로스 iOS 플러그인. iOS 는 기기 시간대를 바꿀 수 없어 항상 안내(Guide) 모드다.
/// - HostDeviceApi: 기기 시간대 읽기 + 설정 앱 열기
/// - ShipBridgeApi: M3 이행용. UserDefaults 에 선박 시간·디데이·불투명도만 저장하는 안전한 스텁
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

// MARK: - ShipBridgeApi (M3 이행용 스텁)

final class ShipBridgeApiImpl: ShipBridgeApi {
  private let defaults = UserDefaults.standard
  private static let minOffset = -12 * 60
  private static let maxOffset = 14 * 60
  private static let step = 30
  private static let halfHourZones: [Int: String] = [
    -570: "Pacific/Marquesas",
    210: "Asia/Tehran",
    270: "Asia/Kabul",
    330: "Asia/Kolkata",
    390: "Asia/Yangon",
    570: "Australia/Darwin",
  ]

  private enum Key {
    static let offset = "doros.offset_min"
    static let ddayTitle = "doros.dday_title"
    static let ddayDate = "doros.dday_date"
    static let opacity = "doros.widget_opacity"
    static let sync = "doros.sync"
    static let log = "doros.log"
  }

  // MARK: 저장 값

  private var offsetMinutes: Int {
    get {
      if defaults.object(forKey: Key.offset) != nil {
        return Self.clamp(defaults.integer(forKey: Key.offset))
      }
      return Self.clamp(TimeZone.current.secondsFromGMT() / 60)
    }
    set { defaults.set(Self.clamp(newValue), forKey: Key.offset) }
  }

  private var widgetOpacity: Int {
    get {
      if defaults.object(forKey: Key.opacity) != nil {
        return min(max(defaults.integer(forKey: Key.opacity), 0), 100)
      }
      return 90
    }
    set { defaults.set(min(max(newValue, 0), 100), forKey: Key.opacity) }
  }

  private var sync: Bool {
    get { defaults.object(forKey: Key.sync) == nil ? true : defaults.bool(forKey: Key.sync) }
    set { defaults.set(newValue, forKey: Key.sync) }
  }

  // MARK: ShipBridgeApi

  func getSnapshot(completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    completion(.success(snapshot()))
  }

  func adjustOffset(deltaMinutes: Int64, completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    offsetMinutes = offsetMinutes + Int(deltaMinutes)
    completion(.success(displayOnly()))
  }

  func setOffset(offsetMinutes: Int64, completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    self.offsetMinutes = Int(offsetMinutes)
    completion(.success(displayOnly()))
  }

  func reapply(completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    completion(.success(displayOnly()))
  }

  func adoptSystemOffset(completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    offsetMinutes = TimeZone.current.secondsFromGMT() / 60
    completion(.success(snapshot()))
  }

  func setSync(enabled: Bool, completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    sync = enabled
    completion(.success(snapshot()))
  }

  func setDday(title: String, date: String?, completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    guard let date = date?.trimmingCharacters(in: .whitespaces), !date.isEmpty else {
      defaults.removeObject(forKey: Key.ddayTitle)
      defaults.removeObject(forKey: Key.ddayDate)
      completion(.success(snapshot()))
      return
    }
    if Self.epochDay(date) == nil {
      completion(.failure(PigeonError(code: "native", message: "날짜 형식 오류: \(date)", details: nil)))
      return
    }
    defaults.set(title.trimmingCharacters(in: .whitespaces), forKey: Key.ddayTitle)
    defaults.set(date, forKey: Key.ddayDate)
    completion(.success(snapshot()))
  }

  func setWidgetOpacity(percent: Int64, completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    widgetOpacity = Int(percent)
    completion(.success(snapshot()))
  }

  func setUseRoot(enabled: Bool, completion: @escaping (Result<ShipSnapshotDto, Error>) -> Void) {
    // iOS 에는 루트 경로가 없다.
    completion(.success(snapshot()))
  }

  func getLog() throws -> String {
    return defaults.string(forKey: Key.log) ?? ""
  }

  func clearLog() throws {
    defaults.removeObject(forKey: Key.log)
  }

  func reportError(message: String, stack: String?) throws {
    NSLog("[doros] %@", message)
  }

  // MARK: 계산

  private func displayOnly() -> ShipSnapshotDto {
    let label = Self.label(offsetMinutes)
    return snapshot(lastOk: true, lastMessage: "선박 시간 \(label) (표시 전용)")
  }

  private func snapshot(lastOk: Bool? = nil, lastMessage: String? = nil) -> ShipSnapshotDto {
    let o = offsetMinutes
    let zoneId = Self.zoneId(o)
    let ddayDate = defaults.string(forKey: Key.ddayDate).flatMap { $0.isEmpty ? nil : $0 }
    let ddayDays = ddayDate.flatMap { Self.daysLeft($0, offsetMinutes: o) }
    let tz = TimeZone.current
    let device = UIDevice.current
    return ShipSnapshotDto(
      offsetMinutes: Int64(o),
      label: Self.label(o),
      zoneId: zoneId,
      systemSupported: zoneId != nil,
      ddayTitle: defaults.string(forKey: Key.ddayTitle) ?? "",
      ddayDate: ddayDate,
      ddayDays: ddayDays.map { Int64($0) },
      ddayLabel: ddayDays.map { Self.ddayLabel($0) },
      widgetOpacity: Int64(widgetOpacity),
      sync: sync,
      useRoot: false,
      rootVerified: nil,
      statusState: 0,
      statusText: "",
      systemZone: tz.identifier,
      systemOffsetMinutes: Int64(tz.secondsFromGMT() / 60),
      autoTimeZone: -1,
      pendingApply: false,
      sentryEnabled: false,
      sdk: 0,
      release: device.systemVersion,
      device: device.model,
      lastOk: lastOk,
      lastMessage: lastMessage
    )
  }

  private static func clamp(_ minutes: Int) -> Int {
    let c = min(max(minutes, minOffset), maxOffset)
    return floorDiv(c + step / 2, step) * step
  }

  private static func label(_ minutes: Int) -> String {
    let sign = minutes < 0 ? "-" : "+"
    let a = abs(minutes)
    if a % 60 == 0 { return "UTC\(sign)\(a / 60)" }
    return "UTC\(sign)\(a / 60):" + String(format: "%02d", a % 60)
  }

  private static func zoneId(_ minutes: Int) -> String? {
    if minutes % 60 != 0 { return halfHourZones[minutes] }
    let h = minutes / 60
    if h == 0 { return "Etc/GMT" }
    return h > 0 ? "Etc/GMT-\(h)" : "Etc/GMT+\(-h)"
  }

  private static func ddayLabel(_ days: Int) -> String {
    if days == 0 { return "D-Day" }
    return days > 0 ? "D-\(days)" : "D+\(-days)"
  }

  private static func daysLeft(_ date: String, offsetMinutes: Int) -> Int? {
    guard let target = epochDay(date) else { return nil }
    let nowMs = Int(Date().timeIntervalSince1970 * 1000)
    let today = floorDiv(nowMs + offsetMinutes * 60_000, 86_400_000)
    return target - today
  }

  private static func epochDay(_ date: String) -> Int? {
    let parts = date.split(separator: "-")
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
      let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2])
    else { return nil }
    var cal = Calendar(identifier: .gregorian)
    guard let utc = TimeZone(identifier: "UTC") else { return nil }
    cal.timeZone = utc
    let comps = DateComponents(year: y, month: m, day: d)
    guard comps.isValidDate(in: cal), let dt = cal.date(from: comps) else { return nil }
    return floorDiv(Int(dt.timeIntervalSince1970 * 1000), 86_400_000)
  }

  private static func floorDiv(_ a: Int, _ b: Int) -> Int {
    let q = a / b
    let r = a % b
    return (r != 0 && ((a < 0) != (b < 0))) ? q - 1 : q
  }
}
