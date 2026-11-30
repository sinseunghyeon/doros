//
//  DorosWidgetBundle.swift
//  DorosWidgetExtension
//
//  도로스 WidgetKit 확장 진입점 (iOS 17+).
//  위젯 하나(kind: DorosWidget)가 홈 화면 작게/중간 + 잠금화면 3종을 모두 맡는다.
//  그래서 Dart 의 HomeWidget.updateWidget(iOSName: 'DorosWidget') 한 번으로 전부 다시 그린다.
//

import SwiftUI
import WidgetKit

@main
struct DorosWidgetBundle: WidgetBundle {
  var body: some Widget {
    DorosWidget()
  }
}
