# 도로스 (Doros) — 저장소 `sinseunghyeon/doros`
선박 시간 위젯 앱 (Flutter, Android · iOS 17+). 위젯 ±1h/±30m 로 선박 시간(UTC 오프셋)을 바꾸고,
crew 빌드는 기기 시스템 시간대도 `Etc/GMT±N` 으로 바꾼다. 사용자용 설명은 README.md 가 기준이다.

## 빌드 종류 (Android flavor)
| flavor | applicationId | 기기 시간대 변경 | 네이티브 |
|---|---|---|---|
| `crew` (지인용) | `com.sinseunghyeon.doros.crew` | O (자기 기기 ADB / 루트 / Device Owner) | ADB·페어링·Wi-Fi 재연결·루트·Device Owner |
| `store` (스토어판) | `com.sinseunghyeon.doros` | X (설정 안내만) | 위젯·시간대 이벤트만. ADB·`WRITE_SECURE_SETTINGS`·Sentry 0건 |

## 구조 원칙
- **Dart 가 앱의 주인이다.** 도메인(오프셋·zoneId·30분 표·디데이·적용 판단 `planApply`), 설정(`SettingsRepository`, `shared_preferences`),
  위젯 스냅샷(`WidgetSnapshot` → `home_widget`), 진단 로그(`DiagnosticLogRepository`), 적용 순서(`ShipTimeService`)를 모두 Dart 에서 한다.
- **MVVM + Riverpod.** 화면당 ViewModel(`Notifier`) 하나, View 는 상태만 그린다. 플랫폼은 `DevicePlatform` 인터페이스
  (`CrewDevicePlatform` / `GuideDevicePlatform` / `FakeDevicePlatform`)를 Provider override 로 갈아 끼운다.
- **폴링 금지.** 기기 시간대·crew 연결 상태·Wi-Fi(`connectivity_plus`)·설정은 스트림으로 받는다 (5초 폴링은 M5 에서 없앰).
- **네이티브는 얇게.** 계약은 Pigeon 한 곳(`pigeons/doros_platform.dart` → `lib/platform/pigeon/*.g.dart`, `packages/doros_platform/**/DorosPlatformPigeon.g.*`).
  생성물은 손대지 말고 `dart run pigeon --input pigeons/doros_platform.dart` 로 다시 만든다.
  - 공용(crew·store): 위젯 렌더러(`android/app/.../ShipTimeWidget.kt`, 스냅샷을 RemoteViews 로 옮기기만), 시간대 이벤트(`DeviceEvents`),
    `HostDeviceApi`, 기존 `ship_time` prefs 이전·미러(`ShipBridgeApi`), 네이티브 진단 버퍼
  - crew 소스셋(`packages/doros_platform/android/src/crew/`): `CrewControlApi`, `ShipTimeController`(apply·재연결 적용), `AdbPriv`·`ShipAdbManager`,
    `WirelessAdb`(Boot/Wi-Fi/KeepAlive), `PairingService`, `Priv`/`RootPriv`(루트), `ShipAdminReceiver`+`res/xml/device_admin.xml`(Device Owner), `CrewPrefs`
  - store 소스셋: `FlavorBridge` 빈 훅뿐
  - 루트·Device Owner 경로는 승현 님 결정으로 **유지**한다 (삭제 금지).
- 위젯 ± 버튼: `HomeWidgetBackgroundIntent`(`doros://widget/adjust?delta=±60/±30`) → Dart `dorosWidgetBackgroundCallback` → `ShipTimeService`.
  Kotlin 은 계산하지 않는다 (Dart 콜백이 아직 없으면 버튼이 앱을 연다).
- iOS (M7, 최소 17.0, 항상 Guide): Swift 플러그인은 `HostDeviceApi`(시간대 읽기·설정 앱 열기) + `deviceTzEvents`(`NSSystemTimeZoneDidChange`·
  `significantTimeChangeNotification`)만. App Group `group.com.sinseunghyeon.doros`(Runner·DorosWidget entitlements, Dart `kIosAppGroupId`).
  WidgetKit 확장 `ios/DorosWidget/`(kind `DorosWidget`: 작게·중간·잠금화면 3종)은 Dart 스냅샷 키(`WidgetKeys`)를 App Group `UserDefaults` 에서 읽어 그리기만 한다.
  중간 위젯 `-1시간`/`+1시간`은 `DorosAdjustIntent`(Runner·확장 두 타깃) → `HomeWidgetBackgroundWorker.run(url:appGroup:)` → 같은 Dart 콜백.
  Dart 는 iOS 에서 `HomeWidget.setAppGroupId` 를 isolate 마다 먼저 부른다(`ensureHomeWidgetAppGroup`).
- **UI (Phase 1.5, Direction 3)**: `lib/app/app_shell.dart` 가 역할 게이트 + `DorosTabBar`. 항해사 시간/사람/일정/설정, 가족·친구 시간/사람/설정
  (`UserRole.tabs`, `decisions.md` 순서). 색·글자·간격·모서리는 `app/theme/doros_theme.dart` 토큰만 쓰고, 바텀시트는 `core/ui/doros_sheet.dart` 의 `DorosSheet` 슬롯을 쓴다.
  진단 로그는 설정 › 진단 기록 하위 화면. crew 전용 설정(ADB·Wi-Fi 없이·루트)은 `capabilities.deviceTzControl` 일 때만 보인다.
- 도메인·저장소 클래스(`features/*/domain`, `data/`, `core/`)는 Riverpod 을 import 하지 않는다 (위젯 isolate 에서도 쓴다).
- 설정 스키마 2 (`kSettingsSchemaVersion`): `doros.user_role`, `doros.ddays`(JSON), `doros.dday_primary_id`, `doros.watch_schedules`(JSON).
  대표 디데이는 항상 예전 키 `doros.dday_title`/`doros.dday_date` 에 비춘다 (위젯 스냅샷·네이티브 미러 호환). 새 설치는 역할 없음 → 역할 고르기, 기존 설치는 항해사.
- 유료 예정 기능은 `core/entitlements/entitlements.dart` 로만 판단한다. 테스트 기간 기본 해제, `--dart-define=DOROS_LOCK_PAID_FEATURES=true` 로 잠금.
  그룹 무료 3명은 테스트 해제와 상관없이 유지.
- DST 없는 대표 도시 표(`core/time/dst_free_cities.dart`)를 고치면 `test/core/dst_free_cities_test.dart`(timezone 패키지 tzdata 로 2025~2028 확인)를 돌린다.
- 시간 계산을 바꾸면 Dart·Kotlin 공통 벡터(`test/fixtures/time_dday_vectors.json`)를 같이 고치고 양쪽 테스트를 돌린다.

## 오류 보고·보안
- 크래시 보고는 `firebase_crashlytics`(`lib/core/crash/crash_reporter.dart`). Sentry·DSN 은 M5 에서 제거했다 — 다시 넣지 않는다.
  `google-services.json` 이 없으면 Crashlytics 는 조용히 꺼진다. 크래시·치명 오류만, 브레드크럼에 시간대·위치·상태를 넣지 않는다.
- 진단 로그는 기기에만 저장하고 6자리 코드·토큰을 가린다 (`redactSensitive`, Kotlin `Prefs.redactLine`).
- ADB 보안 기본값: "Wi-Fi 없이도 동작"(TCP 5555, `adbNoWifi`) **기본 끔**, 켤 때 경고 다이얼로그. ADB 키·`ship_time` prefs 는 백업 제외
  (`backup_rules.xml`, `data_extraction_rules.xml`). 연결 해제 때 `pm revoke … WRITE_SECURE_SETTINGS` 선택 가능.
- store APK 에 crew 코드가 섞이면 안 된다 → `tool/check_store_apk.sh` 가 매니페스트·DEX 를 검사한다.

## 검증 명령
- Dart: `flutter analyze` (0건), `flutter test`
- Kotlin 단위 테스트: `cd android && ./gradlew testCrewDebugUnitTest testStoreDebugUnitTest`
- 빌드: `flutter build apk --debug --flavor crew`, `flutter build apk --debug --flavor store` (release 는 R8 이 있으니 `--release` 도 확인)
- store 검사: `bash tool/check_store_apk.sh` (PASS 여야 함)
- 실제 시스템 시간대 시나리오: `SKIP_CONNECT=1 tool/emulator_test.sh` (google_apis 에뮬레이터 API 33·35, crewDebug `DebugCommandReceiver` 사용, 24개)
  - `RUN_INTEGRATION=1` 을 붙이면 `integration_test/`(위젯 ± Dart 경로·플랫폼 채널)도 같은 기기에서 돈다
  - 단독 실행: `flutter test integration_test --flavor crew -d <serial>`
- iOS(Swift): `flutter build ios --debug --no-codesign`, 시뮬레이터 `flutter run -d <시뮬레이터>`, 포맷은 `xcrun swift-format`
  - `ios/Flutter/*.xcconfig`·`ios/Podfile` 은 로컬 변경이 있을 수 있다 → 위젯 확장은 Podfile 없이 빌드된다(확장은 home_widget 을 링크하지 않음)
- `android/gradlew` 를 직접 쓸 때(Mac): `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`

## 알려진 함정
- libadb `getHostIpAddress()` 는 에뮬레이터에서 호스트 PC(10.0.2.2)를 준다 → 같은 기기 adbd 는 `127.0.0.1` 우선.
- libadb 스트림은 정상 종료 때도 `IOException("Stream closed.")` 를 던질 수 있다 → EOF 로 취급.
- `logcat -s TAG:I TAG:E` 처럼 같은 태그를 두 번 쓰면 마지막 레벨만 적용된다.
- Android 14+ 는 캐시된 앱으로 가는 브로드캐스트를 지연시킨다 → debug 훅은 `-f 268435488`(FOREGROUND) 사용.
- API 30 에뮬레이터는 adbd 가 TCP 를 열지 않아 앱 ADB 연결을 자동화할 수 없다.
- 위젯 백그라운드 isolate 는 앱과 다른 isolate 다 → 설정은 `reload()` 후 쓰고, 앱 복귀 때 다시 읽는다.
- 플러그인 Kotlin 은 crew/store 소스셋이 나뉜다. 공용 코드(`main`)에서 crew 클래스를 부르면 store 빌드가 깨진다 → `FlavorBridge` 훅을 거친다.
- `flutter build ios --simulator` 는 Flutter 3.38 + Xcode 27 에서 실패한다 → 시뮬레이터는 `flutter run -d <시뮬레이터>`.
- iOS 위젯 버튼 인텐트는 앱 프로세스에서 돌아야 Dart 를 부를 수 있다. 확장 프로세스에서는 타임라인만 다시 읽는다(`DorosAdjustIntent`).
  `Embed Foundation Extensions` 단계는 `Thin Binary` 앞에 둔다 (Xcode 15+ "Cycle inside Runner" 방지).

## 규칙
- 커밋: 한국어 제목 한 줄 + 빈 줄 + 변경 요약 bullet. 작업은 브랜치 → PR → `main`.
- push: 원격은 SSH 별칭 `github-sinseunghyeon`(sinseunghyeon 계정). 이 Mac 의 기본 SSH 키는 다른 계정이다.
- `android/local.properties`(SDK 경로 등)와 `google-services.json` 은 커밋하지 않는다.
- 사용자에게 보이는 문구를 바꾸면 README.md 와 앱 안내(`lib/features/settings/presentation/`, `lib/features/device_tz/presentation/`)를 함께 맞춘다.
- 문구는 해요체, 고양이 말투(~냥) 금지. 마스코트는 빈 화면(120)과 적용 완료 시트에만.
