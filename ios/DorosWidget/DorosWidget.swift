//
//  DorosWidget.swift
//  DorosWidgetExtension
//
//  Dart(WidgetSnapshotBuilder)가 App Group UserDefaults 에 써 둔 v1 스냅샷을 "그리기만" 한다.
//  키: lib/core/widget/widget_snapshot.dart 의 WidgetKeys (Android ShipTimeWidget.kt 와 같은 이름).
//  네이티브 판단은 두 가지뿐: 지금 시각에 맞는 디데이 칸 고르기, 기기 오프셋과 선박 시간대 비교.
//

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

// MARK: - 스냅샷 (App Group UserDefaults)

/// WidgetKeys (Dart) 와 같은 키
enum DorosSnapshotKey {
  static let version = "v"
  static let offsetLabel = "offset_label"
  static let clockZone = "clock_zone"
  static let header = "header"
  static let statusMatch = "status_match"
  static let statusMismatch = "status_mismatch"
  static let opacity = "opacity"
  static let ddaySlots = "dday_slots"
}

/// [fromEpochMs] 부터 보일 디데이 라벨 ("D-3 부산")
struct DorosDdaySlot: Decodable, Equatable {
  let from: Int64
  let label: String

  var fromDate: Date { Date(timeIntervalSince1970: TimeInterval(from) / 1000) }
}

struct DorosSnapshot: Equatable {
  static let supportedVersion = 1
  static let defaultHeader = "SHIP TIME"

  var version: Int
  var offsetLabel: String
  var clockZoneId: String
  var header: String
  var statusMatch: String
  var statusMismatch: String
  /// 0...100 (배경만)
  var opacity: Int
  var ddaySlots: [DorosDdaySlot]

  /// 앱을 아직 한 번도 열지 않았을 때: 기기 시간대를 선박 시간으로 보여 준다
  static func fallback(now: Date = Date(), device: TimeZone = .current) -> DorosSnapshot {
    let minutes = device.secondsFromGMT(for: now) / 60
    return DorosSnapshot(
      version: 0,
      offsetLabel: DorosTime.offsetLabel(minutes: minutes),
      clockZoneId: device.identifier,
      header: defaultHeader,
      statusMatch: "앱을 열어 선박 시간을 정하세요",
      statusMismatch: "앱을 열어 선박 시간을 정하세요",
      opacity: 100,
      ddaySlots: []
    )
  }

  /// 위젯 갤러리 미리보기 (목업: 10:03 · UTC+4 · 부산 D-3)
  static let preview = DorosSnapshot(
    version: supportedVersion,
    offsetLabel: "UTC+4",
    clockZoneId: "Etc/GMT-4",
    header: "D-3 부산",
    statusMatch: "기기 시계와 같음",
    statusMismatch: "기기 시계와 다름",
    opacity: 100,
    ddaySlots: []
  )

  /// App Group 에서 읽는다. 버전 키가 없거나 지원하지 않는 버전이면 nil.
  /// Dart 는 v 를 마지막에 쓰므로 v 가 보이면 나머지 키도 이미 있다.
  static func load(
    from defaults: UserDefaults? = UserDefaults(suiteName: DorosWidgetShared.appGroup)
  ) -> DorosSnapshot? {
    guard let d = defaults, let v = (d.object(forKey: DorosSnapshotKey.version) as? NSNumber)?.intValue,
      v >= 1, v <= supportedVersion
    else { return nil }
    let slotsJson = d.string(forKey: DorosSnapshotKey.ddaySlots) ?? "[]"
    let slots =
      (try? JSONDecoder().decode([DorosDdaySlot].self, from: Data(slotsJson.utf8)))?
      .sorted { $0.from < $1.from } ?? []
    let opacity = (d.object(forKey: DorosSnapshotKey.opacity) as? NSNumber)?.intValue ?? 100
    return DorosSnapshot(
      version: v,
      offsetLabel: d.string(forKey: DorosSnapshotKey.offsetLabel) ?? "UTC",
      clockZoneId: d.string(forKey: DorosSnapshotKey.clockZone) ?? "Etc/GMT",
      header: d.string(forKey: DorosSnapshotKey.header) ?? defaultHeader,
      statusMatch: d.string(forKey: DorosSnapshotKey.statusMatch) ?? "",
      statusMismatch: d.string(forKey: DorosSnapshotKey.statusMismatch) ?? "",
      opacity: min(max(opacity, 0), 100),
      ddaySlots: slots
    )
  }

  /// 선박 시간대 (Etc/GMT-9, Asia/Kolkata, GMT+01:30 …). 못 읽으면 오프셋 라벨로.
  var shipTimeZone: TimeZone {
    DorosTime.timeZone(id: clockZoneId) ?? DorosTime.timeZone(id: offsetLabel) ?? TimeZone(secondsFromGMT: 0)!
  }

  /// Dart WidgetSnapshot.headerAt 과 같은 규칙: from ≤ now 인 마지막 칸, 없으면 header
  func header(at date: Date) -> String {
    let nowMs = Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
    var h = header
    for s in ddaySlots {
      if s.from <= nowMs { h = s.label } else { break }
    }
    return h
  }

  /// 디데이가 없으면 nil (기본 머리글 SHIP TIME 은 보이지 않는다)
  func ddayLabel(at date: Date) -> String? {
    let h = header(at: date).trimmingCharacters(in: .whitespaces)
    return h.isEmpty || h == Self.defaultHeader ? nil : h
  }

  /// 다음 자정(다음 디데이 칸 시작) — 없으면 nil
  func nextSlotStart(after date: Date) -> Date? {
    ddaySlots.map(\.fromDate).first { $0 > date }
  }
}

// MARK: - 시간 도우미

enum DorosTime {
  /// "UTC+9" / "UTC+9:30" / "UTC-3" (Dart offsetLabel 과 같은 형식)
  static func offsetLabel(minutes: Int) -> String {
    let sign = minutes < 0 ? "-" : "+"
    let a = abs(minutes)
    if a % 60 == 0 { return "UTC\(sign)\(a / 60)" }
    return "UTC\(sign)\(a / 60):\(String(format: "%02d", a % 60))"
  }

  /// IANA ID 또는 "GMT+01:30" · "UTC+5:30" · "UTC-3" 형식
  static func timeZone(id: String) -> TimeZone? {
    let s = id.trimmingCharacters(in: .whitespaces)
    if s.isEmpty { return nil }
    if let minutes = parseFixedOffset(s) {
      return TimeZone(secondsFromGMT: minutes * 60)
    }
    return TimeZone(identifier: s)
  }

  /// "GMT+01:30" · "UTC+5:30" · "UTC-3" · "GMT" → 분. Etc/GMT±N 은 IANA 로 맡긴다.
  static func parseFixedOffset(_ s: String) -> Int? {
    let upper = s.uppercased()
    let prefix: String
    if upper.hasPrefix("GMT") {
      prefix = "GMT"
    } else if upper.hasPrefix("UTC") {
      prefix = "UTC"
    } else {
      return nil
    }
    let rest = upper.dropFirst(prefix.count)
    if rest.isEmpty { return 0 }
    guard let signChar = rest.first, signChar == "+" || signChar == "-" else { return nil }
    let sign = signChar == "-" ? -1 : 1
    let parts = rest.dropFirst().split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 1 || parts.count == 2, let h = Int(parts[0]), h >= 0, h <= 14 else {
      return nil
    }
    var m = 0
    if parts.count == 2 {
      guard let mm = Int(parts[1]), mm >= 0, mm < 60 else { return nil }
      m = mm
    }
    return sign * (h * 60 + m)
  }

  /// "+4" / "+5:30" / "-3" (잠금화면 원형용)
  static func shortOffset(minutes: Int) -> String {
    String(offsetLabel(minutes: minutes).dropFirst(3))
  }

  static func clockText(_ date: Date, in zone: TimeZone) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = "HH:mm"
    return f.string(from: date)
  }

  /// 분 경계로 내림
  static func minuteStart(_ date: Date) -> Date {
    let t = date.timeIntervalSince1970
    return Date(timeIntervalSince1970: t - t.truncatingRemainder(dividingBy: 60))
  }
}

// MARK: - 타임라인

struct DorosEntry: TimelineEntry {
  let date: Date
  let snapshot: DorosSnapshot
  /// 앱이 스냅샷을 아직 쓰지 않았음
  let isFallback: Bool
  /// 이 항목을 만들 때의 기기 오프셋(분)
  let deviceOffsetMinutes: Int

  var shipZone: TimeZone { snapshot.shipTimeZone }
  var shipOffsetMinutes: Int { shipZone.secondsFromGMT(for: date) / 60 }
  var clock: String { DorosTime.clockText(date, in: shipZone) }
  var offsetLabel: String { isFallback ? DorosTime.offsetLabel(minutes: shipOffsetMinutes) : snapshot.offsetLabel }
  var matchesDevice: Bool { deviceOffsetMinutes == shipOffsetMinutes }
  var status: String { matchesDevice ? snapshot.statusMatch : snapshot.statusMismatch }
  var deviceLabel: String { "기기 \(DorosTime.offsetLabel(minutes: deviceOffsetMinutes))" }
  var dday: String? { snapshot.ddayLabel(at: date) }
}

struct DorosTimelineProvider: TimelineProvider {
  /// 한 번에 미리 만드는 분 단위 항목 수 (시계가 1분마다 바뀜). 끝나면 다시 읽는다(1시간마다).
  static let minutesPerTimeline = 60

  func placeholder(in context: Context) -> DorosEntry {
    entry(at: Date(), snapshot: .preview, isFallback: false)
  }

  func getSnapshot(in context: Context, completion: @escaping (DorosEntry) -> Void) {
    if context.isPreview {
      completion(entry(at: Date(), snapshot: .preview, isFallback: false))
      return
    }
    completion(currentEntries(from: Date(), count: 1)[0])
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DorosEntry>) -> Void) {
    let now = Date()
    let entries = currentEntries(from: now, count: Self.minutesPerTimeline)
    // 1시간마다(또는 그 안에 오는 다음 디데이 칸=선박 자정 직후) 다시 읽는다.
    // 디데이 7일치는 항목마다 날짜로 골라서, 자정이 지나도 Dart 없이 바뀐다.
    var refresh = entries.last.map { $0.date.addingTimeInterval(60) } ?? now.addingTimeInterval(3600)
    if let snap = entries.first?.snapshot, let next = snap.nextSlotStart(after: now), next < refresh {
      refresh = next.addingTimeInterval(1)
    }
    completion(Timeline(entries: entries, policy: .after(refresh)))
  }

  private func currentEntries(from now: Date, count: Int) -> [DorosEntry] {
    let loaded = DorosSnapshot.load()
    let snapshot = loaded ?? .fallback(now: now)
    NSTimeZone.resetSystemTimeZone()
    let start = DorosTime.minuteStart(now)
    return (0..<max(count, 1)).map { i in
      let date = i == 0 ? now : start.addingTimeInterval(TimeInterval(i * 60))
      return entry(at: date, snapshot: snapshot, isFallback: loaded == nil)
    }
  }

  private func entry(at date: Date, snapshot: DorosSnapshot, isFallback: Bool) -> DorosEntry {
    DorosEntry(
      date: date,
      snapshot: snapshot,
      isFallback: isFallback,
      deviceOffsetMinutes: TimeZone.current.secondsFromGMT(for: date) / 60
    )
  }
}

// MARK: - 색

enum DorosPalette {
  static func dynamic(light: UInt32, dark: UInt32) -> Color {
    Color(
      uiColor: UIColor { traits in
        UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
      })
  }

  static let background = dynamic(light: 0xF3F2EE, dark: 0x141414)
  static let primary = dynamic(light: 0x16171A, dark: 0xF1F0EC)
  static let secondary = dynamic(light: 0x6B6B70, dark: 0xA3A3A8)
  static let accent = dynamic(light: 0x2453C6, dark: 0x93A6EE)
  static let match = dynamic(light: 0x1E7A3C, dark: 0x6FCB8B)
  static let mismatch = dynamic(light: 0xC77A0A, dark: 0xF2B04A)
  static let buttonFill = dynamic(light: 0xE6E5E0, dark: 0x2A2A2C)
}

extension UIColor {
  convenience init(rgb: UInt32) {
    self.init(
      red: CGFloat((rgb >> 16) & 0xFF) / 255,
      green: CGFloat((rgb >> 8) & 0xFF) / 255,
      blue: CGFloat(rgb & 0xFF) / 255,
      alpha: 1
    )
  }
}

// MARK: - 화면

struct DorosWidgetEntryView: View {
  @Environment(\.widgetFamily) private var family
  let entry: DorosEntry

  var body: some View {
    content
      .widgetURL(DorosWidgetShared.openURL)
      .containerBackground(for: .widget) { background }
  }

  @ViewBuilder private var content: some View {
    switch family {
    case .systemMedium: DorosMediumView(entry: entry)
    case .accessoryCircular: DorosCircularView(entry: entry)
    case .accessoryRectangular: DorosRectangularView(entry: entry)
    case .accessoryInline: DorosInlineView(entry: entry)
    default: DorosSmallView(entry: entry)
    }
  }

  @ViewBuilder private var background: some View {
    switch family {
    case .accessoryCircular, .accessoryRectangular, .accessoryInline:
      AccessoryWidgetBackground().opacity(family == .accessoryCircular ? 1 : 0)
    default:
      DorosPalette.background.opacity(Double(entry.snapshot.opacity) / 100)
    }
  }
}

/// 작게: 선박 시간 · 큰 시계 · UTC 오프셋 · (불일치면) 기기 오프셋, 아니면 디데이/상태
struct DorosSmallView: View {
  let entry: DorosEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("선박 시간")
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(DorosPalette.secondary)
      Spacer(minLength: 0)
      Text(entry.clock)
        .font(.system(size: 44, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .minimumScaleFactor(0.6)
        .lineLimit(1)
        .foregroundStyle(DorosPalette.primary)
      Text(entry.offsetLabel)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(DorosPalette.accent)
      Spacer(minLength: 0)
      footer
        .font(.system(size: 13, weight: .medium))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  @ViewBuilder private var footer: some View {
    if entry.isFallback {
      Text(entry.snapshot.statusMatch).foregroundStyle(DorosPalette.secondary)
    } else if !entry.matchesDevice {
      Text(entry.deviceLabel).foregroundStyle(DorosPalette.mismatch)
    } else if let dday = entry.dday {
      Text(dday).foregroundStyle(DorosPalette.secondary)
    } else {
      Text(entry.status).foregroundStyle(DorosPalette.secondary)
    }
  }
}

/// 중간: 작게 + 기기 비교 상태 · 디데이 + iOS 17 버튼(-1시간 / +1시간)
struct DorosMediumView: View {
  let entry: DorosEntry

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text("선박 시간")
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(DorosPalette.secondary)
        Spacer(minLength: 0)
        Text(entry.clock)
          .font(.system(size: 46, weight: .semibold, design: .rounded))
          .monospacedDigit()
          .minimumScaleFactor(0.6)
          .lineLimit(1)
          .foregroundStyle(DorosPalette.primary)
        Text(entry.offsetLabel)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(DorosPalette.accent)
        Spacer(minLength: 0)
        statusLine
          .font(.system(size: 12, weight: .medium))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

      VStack(spacing: 8) {
        adjustButton(deltaMinutes: 60, title: "+1시간")
        adjustButton(deltaMinutes: -60, title: "−1시간")
      }
      .frame(width: 92)
    }
  }

  private var statusLine: some View {
    let status = entry.isFallback ? entry.snapshot.statusMatch : entry.status
    let parts =
      entry.matchesDevice || entry.isFallback
      ? [status, entry.dday].compactMap { $0 }
      : [status, entry.deviceLabel]
    let color =
      entry.isFallback
      ? DorosPalette.secondary : (entry.matchesDevice ? DorosPalette.match : DorosPalette.mismatch)
    return Text(parts.joined(separator: " · ")).foregroundStyle(color)
  }

  private func adjustButton(deltaMinutes: Int, title: String) -> some View {
    Button(intent: DorosAdjustIntent(deltaMinutes: deltaMinutes)) {
      Text(title)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(DorosPalette.primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Capsule().fill(DorosPalette.buttonFill))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(deltaMinutes > 0 ? "선박 시간 1시간 앞으로" : "선박 시간 1시간 뒤로")
  }
}

/// 잠금화면 원형: 시계 + 짧은 오프셋
struct DorosCircularView: View {
  let entry: DorosEntry

  var body: some View {
    VStack(spacing: 0) {
      Text(entry.clock)
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .minimumScaleFactor(0.6)
        .lineLimit(1)
      Text(DorosTime.shortOffset(minutes: entry.shipOffsetMinutes))
        .font(.system(size: 11, weight: .medium))
        .lineLimit(1)
    }
    .widgetAccentable()
    .accessibilityLabel("선박 시간 \(entry.clock) \(entry.offsetLabel)")
  }
}

/// 잠금화면 직사각형: 선박 시계 · 오프셋 / 디데이 또는 상태
struct DorosRectangularView: View {
  let entry: DorosEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text("선박 시간")
        .font(.system(size: 12, weight: .medium))
        .widgetAccentable()
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(entry.clock)
          .font(.system(size: 22, weight: .semibold, design: .rounded))
          .monospacedDigit()
        Text(entry.offsetLabel)
          .font(.system(size: 13, weight: .semibold))
      }
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      Text(entry.matchesDevice ? (entry.dday ?? entry.status) : entry.deviceLabel)
        .font(.system(size: 12))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// 잠금화면 한 줄 (시계 위)
struct DorosInlineView: View {
  let entry: DorosEntry

  var body: some View {
    let tail = entry.dday.map { " · \($0)" } ?? ""
    Text("선박 \(entry.clock) \(entry.offsetLabel)\(tail)")
  }
}

// MARK: - 위젯

struct DorosWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: DorosWidgetShared.kind, provider: DorosTimelineProvider()) { entry in
      DorosWidgetEntryView(entry: entry)
    }
    .configurationDisplayName("도로스 선박 시간")
    .description("선박 시간과 디데이를 보여 줘요. 중간 크기에서는 ±1시간 버튼으로 선박 시간만 바꿔요.")
    .supportedFamilies([
      .systemSmall,
      .systemMedium,
      .accessoryCircular,
      .accessoryRectangular,
      .accessoryInline,
    ])
  }
}

#Preview(as: .systemSmall) {
  DorosWidget()
} timeline: {
  DorosEntry(date: .now, snapshot: .preview, isFallback: false, deviceOffsetMinutes: 240)
  DorosEntry(date: .now, snapshot: .preview, isFallback: false, deviceOffsetMinutes: 540)
}

#Preview(as: .systemMedium) {
  DorosWidget()
} timeline: {
  DorosEntry(date: .now, snapshot: .preview, isFallback: false, deviceOffsetMinutes: 240)
}
