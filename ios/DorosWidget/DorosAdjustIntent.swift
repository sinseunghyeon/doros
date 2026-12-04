//
//  DorosAdjustIntent.swift
//  Runner + DorosWidgetExtension (두 타깃에 모두 들어간다)
//
//  iOS 17 인터랙티브 위젯 버튼(-1시간 / +1시간)의 AppIntent.
//  위젯 확장 프로세스에서 바로 실행된다 (앱을 깨우지 않아 즉시 반영):
//  App Group 스냅샷의 선박 오프셋을 직접 고쳐 다시 그리고, 변화량을 pending_delta 에 쌓는다.
//  선박 오프셋의 원본은 여전히 Dart 설정이다 — 앱이 뜨거나 돌아올 때
//  ShipControllerNotifier.refresh → WidgetBridge.takePendingAdjust 가 변화량을 가져가 반영하고
//  스냅샷을 다시 쓴다 (디데이·상태 문구도 그때 정확히 맞춰진다).
//

import AppIntents
import Foundation
import WidgetKit

#if canImport(home_widget)
  import home_widget
#endif

/// 앱 · 위젯 확장이 함께 쓰는 값 (Dart: kIosAppGroupId · kIosWidgetKind · kWidgetUriScheme)
enum DorosWidgetShared {
  /// Runner.entitlements · DorosWidget.entitlements 의 App Group
  static let appGroup = "group.com.rimzi.doros"

  /// WidgetKit kind (Dart HomeWidget.updateWidget(iOSName:) 와 같은 값)
  static let kind = "DorosWidget"

  /// 위젯을 누르면 앱을 연다 (Dart 콜백은 이 URI 를 무시한다)
  static let openURL = URL(string: "doros://widget/open?homeWidget")!

  /// home_widget 이 registerInteractivityCallback 때 App Group 에 남기는 키
  static let dispatcherKey = "home_widget.internal.background.dispatcher"
  static let callbackKey = "home_widget.internal.background.callback"

  /// 위젯이 먼저 반영한 오프셋 변화(분) 누적 (Dart kWidgetPendingDeltaKey)
  static let pendingDeltaKey = "pending_delta"

  /// Dart kMinOffsetMinutes · kMaxOffsetMinutes
  static let minOffset = -12 * 60
  static let maxOffset = 14 * 60

  /// 스냅샷의 선박 오프셋을 [deltaMinutes] 만큼 바로 옮긴다. 실제로 바뀐 분을 돌려준다.
  /// - offset_label · clock_zone 을 새 고정 오프셋으로 쓴다
  /// - 디데이 칸 시작 시각(선박 자정)도 같은 만큼 옮긴다 (오프셋이 늘면 UTC 로는 더 이르다)
  /// - 바뀐 만큼 pending_delta 에 더한다
  @discardableResult
  static func applyOptimistic(
    deltaMinutes: Int,
    defaults: UserDefaults? = UserDefaults(suiteName: appGroup)
  ) -> Int {
    guard let d = defaults,
      let label = d.string(forKey: offsetLabelKey),
      let current = parseOffsetLabel(label)
    else { return 0 }
    let next = min(max(current + deltaMinutes, minOffset), maxOffset)
    let moved = next - current
    if moved == 0 { return 0 }
    d.set(offsetLabel(minutes: next), forKey: offsetLabelKey)
    d.set(fixedZoneId(minutes: next), forKey: clockZoneKey)
    if let json = d.string(forKey: ddaySlotsKey),
      let raw = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]],
      !raw.isEmpty
    {
      let shift = Int64(moved) * 60_000
      let shifted: [[String: Any]] = raw.map { slot in
        var s = slot
        if let from = (slot["from"] as? NSNumber)?.int64Value { s["from"] = from - shift }
        return s
      }
      if let out = try? JSONSerialization.data(withJSONObject: shifted),
        let str = String(data: out, encoding: .utf8)
      {
        d.set(str, forKey: ddaySlotsKey)
      }
    }
    d.set(d.integer(forKey: pendingDeltaKey) + moved, forKey: pendingDeltaKey)
    return moved
  }

  // 앱 타깃(Runner)에도 들어가는 파일이라 위젯 전용 DorosSnapshotKey · DorosTime 을 쓰지 않는다.
  // 키 이름은 Dart WidgetKeys 와 같다.
  static let offsetLabelKey = "offset_label"
  static let clockZoneKey = "clock_zone"
  static let ddaySlotsKey = "dday_slots"

  /// "UTC+9" · "UTC+5:30" · "UTC-3" · "UTC" → 분 (Dart offsetLabel 형식)
  static func parseOffsetLabel(_ s: String) -> Int? {
    let t = s.trimmingCharacters(in: .whitespaces).uppercased()
    guard t.hasPrefix("UTC") || t.hasPrefix("GMT") else { return nil }
    let rest = t.dropFirst(3)
    if rest.isEmpty { return 0 }
    guard let c = rest.first, c == "+" || c == "-" else { return nil }
    let parts = rest.dropFirst().split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 1 || parts.count == 2, let h = Int(parts[0]), (0...14).contains(h) else {
      return nil
    }
    let m = parts.count == 2 ? Int(parts[1]) ?? -1 : 0
    guard (0..<60).contains(m) else { return nil }
    return (c == "-" ? -1 : 1) * (h * 60 + m)
  }

  /// "UTC+9" / "UTC+9:30" / "UTC-3"
  static func offsetLabel(minutes: Int) -> String {
    let sign = minutes < 0 ? "-" : "+"
    let a = abs(minutes)
    if a % 60 == 0 { return "UTC\(sign)\(a / 60)" }
    return "UTC\(sign)\(a / 60):\(String(format: "%02d", a % 60))"
  }

  /// "GMT+09:00" (위젯 DorosTime.timeZone(id:) 이 읽는 고정 오프셋 ID)
  static func fixedZoneId(minutes: Int) -> String {
    let sign = minutes < 0 ? "-" : "+"
    let a = abs(minutes)
    return "GMT\(sign)\(String(format: "%02d:%02d", a / 60, a % 60))"
  }

  /// Dart 콜백이 너무 오래 걸리거나 엔진이 안 뜰 때 인텐트를 끝내는 시간
  static let dartTimeoutNanos: UInt64 = 25_000_000_000

  static func adjustURL(deltaMinutes: Int) -> URL {
    var c = URLComponents()
    c.scheme = "doros"
    c.host = "widget"
    c.path = "/adjust"
    c.queryItems = [URLQueryItem(name: "delta", value: String(deltaMinutes))]
    return c.url!
  }

  static var isAppExtension: Bool {
    Bundle.main.bundleURL.pathExtension == "appex"
  }

  /// 앱이 한 번이라도 Dart 콜백을 등록했는지 (없으면 home_widget 이 강제 언래핑으로 죽는다)
  static func hasRegisteredDartCallback(_ defaults: UserDefaults? = UserDefaults(suiteName: appGroup))
    -> Bool
  {
    guard let d = defaults else { return false }
    return d.object(forKey: dispatcherKey) is NSNumber && d.object(forKey: callbackKey) is NSNumber
  }
}

@available(iOS 17.0, *)
struct DorosAdjustIntent: AppIntent {
  static var title: LocalizedStringResource = "선박 시간 조정"
  static var description = IntentDescription("선박 시간(앱 오프셋)만 바꿉니다. 기기 시간대는 바꾸지 않습니다.")
  static var isDiscoverable: Bool = false

  /// 분 단위 (−60 / +60 · ±30)
  @Parameter(title: "분", default: 60)
  var deltaMinutes: Int

  init() {}

  init(deltaMinutes: Int) {
    self.deltaMinutes = deltaMinutes
  }

  func perform() async throws -> some IntentResult {
    // 위젯 확장에서 바로 반영 (앱 · Flutter 엔진을 띄우지 않는다)
    DorosWidgetShared.applyOptimistic(deltaMinutes: deltaMinutes)
    WidgetCenter.shared.reloadTimelines(ofKind: DorosWidgetShared.kind)
    return .result()
  }
}

#if canImport(home_widget)
  /// HomeWidgetBackgroundWorker.run 은 엔진 준비를 기다리며 끝나지 않을 수 있어 시간 제한을 둔다.
  @available(iOS 17.0, *)
  enum DorosDartCallbackRunner {
    static func run(url: URL) async {
      await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        let once = ResumeOnce(continuation)
        Task {
          await HomeWidgetBackgroundWorker.run(url: url, appGroup: DorosWidgetShared.appGroup)
          once.resume()
        }
        Task {
          try? await Task.sleep(nanoseconds: DorosWidgetShared.dartTimeoutNanos)
          once.resume()
        }
      }
    }
  }

  /// 두 경로(완료 · 시간 초과) 중 먼저 온 쪽만 continuation 을 이어 준다.
  final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
      self.continuation = continuation
    }

    func resume() {
      lock.lock()
      let c = continuation
      continuation = nil
      lock.unlock()
      c?.resume()
    }
  }
#endif
