//
//  DorosAdjustIntent.swift
//  Runner + DorosWidgetExtension (두 타깃에 모두 들어간다)
//
//  iOS 17 인터랙티브 위젯 버튼(-1시간 / +1시간)의 AppIntent.
//  Android 와 같은 URI(doros://widget/adjust?delta=±60)를 home_widget 의
//  HomeWidgetBackgroundWorker 로 넘겨, 앱이 등록해 둔 Dart 콜백
//  dorosWidgetBackgroundCallback(lib/background/widget_callback.dart)이 처리한다.
//  Dart 가 오프셋 저장 → 스냅샷 갱신 → updateWidget(iOSName: DorosWidget) 까지 한다.
//
//  - 앱 프로세스(Runner, home_widget 링크됨): Dart 콜백 실행.
//  - 위젯 확장 프로세스(home_widget 없음 · Flutter 엔진 없음): Dart 를 부를 수 없어
//    타임라인만 다시 읽는다. 선박 오프셋은 Dart 가 주인이라 여기서 바꾸지 않는다.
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
    let url = DorosWidgetShared.adjustURL(deltaMinutes: deltaMinutes)
    #if canImport(home_widget)
      if !DorosWidgetShared.isAppExtension && DorosWidgetShared.hasRegisteredDartCallback() {
        await DorosDartCallbackRunner.run(url: url)
      }
    #endif
    WidgetCenter.shared.reloadTimelines(ofKind: DorosWidgetShared.kind)
    return .result()
  }
}

/// 위젯 버튼은 기본으로 위젯 확장 프로세스에서 실행돼 Dart 콜백을 못 부른다.
/// 확장에서는 이 적합성을 없애서(home_widget 권장 방식) 시스템이 앱 프로세스에서 인텐트를 돌리게 한다.
@available(iOS 17.0, *)
@available(iOSApplicationExtension, unavailable)
extension DorosAdjustIntent: ForegroundContinuableIntent {}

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
