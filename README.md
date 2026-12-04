# 도로스 (Doros) — 선박 시간 위젯

> 저장소 `sinseunghyeon/doros` · 앱 이름 **도로스**
> Android 빌드는 두 가지입니다: **crew**(지인용, `com.rimzi.doros.crew`) · **store**(스토어판, `com.rimzi.doros`)

홈 화면 위젯의 **[−1h] [−30m] [+30m] [+1h]** 버튼 한 번으로 선박 시간을 조정합니다.
**crew** 빌드는 **무선 디버깅(ADB)**이 연결되어 있으면 **기기 시스템 시간대도 같이** 바꿉니다 (루트·Device Owner 경로도 선택 사항으로 지원).
**store** 빌드는 기기 시간대를 바꾸지 않고, 선박 시간 표시와 기기 설정 안내만 합니다.

- 기기 시계(UTC)는 건드리지 않고 **시간대만** `Etc/GMT±N`으로 바꿉니다. 그래서 UTC 기준이 틀어지지 않습니다.
- 처음 한 번만 **알림에서 6자리 페어링 코드**를 입력하면 됩니다. 이후에는 재부팅해도 앱이 무선 디버깅을 **자동으로 켜고 다시 연결**합니다 (crew).
- 권한이 없거나 Wi-Fi가 없어도 위젯은 "표시 전용"으로 동작합니다. 위젯의 TextClock이 선박 시간을 표시합니다.
- **30분 단위**도 조정할 수 있습니다. 다만 시스템 시간대는 tzdata에 있는 ID만 받으므로, DST 없는 실제 시간대가 있는 값만 기기 시간대까지 바꿉니다.

  | 오프셋 | 적용 시간대 |
  |---|---|
  | UTC−9:30 | `Pacific/Marquesas` |
  | UTC+3:30 | `Asia/Tehran` |
  | UTC+4:30 | `Asia/Kabul` |
  | UTC+5:30 | `Asia/Kolkata` |
  | UTC+6:30 | `Asia/Yangon` |
  | UTC+9:30 | `Australia/Darwin` |

  나머지 30분 값(예: UTC+1:30)은 위젯과 앱에만 표시하고 기기 시계는 바꾸지 않습니다 (상태: "표시 전용").
- **탭 (1.5단계)**: 처음 실행 때 역할을 고릅니다 (설정 › 역할에서 바꿈. 업데이트한 기존 사용자는 항해사로 시작).
  - 항해사: **시간 / 사람 / 일정 / 설정** — 탭 순서는 `decisions.md`·디자인 스펙(Direction 3)을 따릅니다.
  - 가족·친구: **시간 / 사람 / 설정** (일정은 3단계에서 항해사가 공유한 것만 보임).
  - 예전 '기록' 탭은 **설정 › 진단 기록**(뒤로가기 있는 하위 화면)으로 옮겼습니다.
- **디데이 (일정 탭)**: 입출항·하선·기타 일정을 여러 개 등록하고, 그중 하나를 **대표(위젯에 표시)** 로 고릅니다. 대표 일정이 앱과 위젯 머리글에 `D-12 부산`처럼 표시됩니다 (위젯에는 포트만, 나라는 앱 안과 공유할 때만 나옵니다). 입출항은 시작일~마지막 날 기간으로 넣고, 기간 중에는 `부산 2일째`로 바뀝니다.
  고르지 않으면 가장 가까운 다가오는 일정이 대표입니다. 날짜는 선박 시간 기준으로 세고, 위젯은 선박 시간 자정에 갱신됩니다 (비정확 알람이라 몇 분 늦을 수 있음).
  예전 단일 디데이는 목록의 첫 일정으로 그대로 이어지고, 대표 일정은 계속 예전 키(`doros.dday_title`/`doros.dday_date`, 기간이면 `doros.dday_end_date` 추가)에도 비춰 둡니다. 저장된 일정에 `country`·`end` 가 없으면 나라 없음 · 하루짜리로 읽습니다.
- **반복 당직 (일정 탭)**: 4시간 교대·6시간 교대·일과(08–12·13–17)·직접 입력. 선박 시간 기준으로 지금 당직인지·다음 당직이 언제인지 계산합니다.
- **유료 예정 기능**: 디데이 2개 이상과 반복 당직은 `Entitlements` 로 막을 수 있게 해 두었고, **테스트 기간에는 모두 열려 있습니다**.
  잠근 상태를 보려면 `--dart-define=DOROS_LOCK_PAID_FEATURES=true`. 그룹은 무료 3명까지(3단계).
- **기기 시계 맞추기 (store·iOS)**: 시간 탭 안내 카드와 설정 › 시간대별 추천 도시에서, 오프셋마다 **서머타임이 없는 대표 도시**를 알려주고 날짜·시간 설정을 엽니다
  (예: UTC+9 서울, UTC+3 리야드, UTC−5 보고타, UTC+13 누쿠알로파, UTC+14 키리티마티. UTC−12 는 사람이 사는 도시가 없어 앱·위젯에만 표시).
- **위젯 투명도**: 설정 탭의 "위젯 배경 불투명도"(0~100%)로 위젯 배경만 투명하게 합니다. 글자와 버튼은 그대로입니다.

## 구조

**Dart 가 앱의 주인이고, 네이티브는 얇게** 둡니다. 상태·시간대 계산·디데이·적용 판단·저장·위젯 스냅샷·진단 로그는 모두 Dart 에 있고,
Kotlin 은 Flutter 나 공개 패키지가 못 하는 일(시스템 시간대 바꾸기, 위젯 RemoteViews 그리기, 시간대 변경 이벤트)만 합니다.

```
lib/                                   Flutter (MVVM + Riverpod)
  main.dart                            진입점: ProviderScope, flavor 에 맞는 DevicePlatform, Crashlytics, 위젯 콜백 등록
  app.dart                             MaterialApp (Direction 3 라이트/다크 테마, 시스템 따라감)
  app/app_shell.dart                   역할 게이트(처음 실행 시 역할 고르기) + 커스텀 하단 탭 + 스낵바·생명주기
  app/providers.dart                   Riverpod Provider (Repository·DevicePlatform·스트림·Entitlements·역할·현재 탭)
  app/theme/doros_theme.dart           디자인 토큰: DorosColors(라이트/다크)·DorosType(Pretendard, tnum)·DorosSpace·DorosRadii
  core/ui/                             DorosSheet(공통 바텀시트 슬롯), DorosTabBar, LargeTitle·SectionHeader·EmptyState·마스코트
  core/entitlements/entitlements.dart  유료 예정 기능 게이트 (테스트 기간 해제, 그룹 무료 3명)
  core/time/                           순수 Dart 도메인: 오프셋·zoneId·30분 표, 디데이, DST 없는 대표 도시 표(dst_free_cities.dart)
  features/watch/presentation/         시간 탭: TimeScreen + TimeViewModel, 시간대 시트, 시간 눈금, 가족용 빈 시간 화면
  features/schedule/                   일정 탭: domain(DdayEntry·WatchSchedule·다음 당직 계산) + presentation(ScheduleViewModel, 편집 화면)
  features/people/presentation/        사람 탭 (1.5단계는 빈 화면. 그룹 연결은 3단계)
  features/settings/presentation/      설정 탭 + SettingsViewModel, crew 기기 시간대 섹션, 진단 기록(LogViewModel)
  features/device_tz/                  store·iOS 기기 시간대 직접 변경 안내, 시간대별 추천 도시 표
  features/onboarding/                 UserRole(항해사/가족·친구)·AppTab, 역할 고르기 화면
  core/widget/widget_snapshot.dart     위젯 스냅샷(home_widget 키) 만들기
  core/crash/crash_reporter.dart       firebase_crashlytics (크래시·치명 오류만)
  core/logging/redact.dart             6자리 코드·토큰 가리기
  data/settings_repository.dart        설정 원본 (shared_preferences, 기존 네이티브 값 1회 이전)
  data/diagnostic_log_repository.dart  진단 로그 원본 (기기에만 저장)
  features/watch/application/ship_time_service.dart  오프셋 저장 → 스냅샷 → (crew) apply(zoneId)
  background/widget_callback.dart      위젯 ± 버튼의 백그라운드 콜백 (HomeWidgetBackgroundIntent)
  platform/                            DevicePlatform 인터페이스: Crew / Guide(store·iOS) / Fake, WidgetBridge, Pigeon 래퍼
pigeons/doros_platform.dart            네이티브 계약 (Pigeon). 생성물은 직접 고치지 않음
packages/doros_platform/               로컬 플러그인 (Pigeon 구현)
  android/src/main/      공용: DorosPlatformPlugin, HostDeviceApiImpl, DeviceEvents(시간대·crew 상태 이벤트),
                         ShipBridgeApiImpl(기존 ship_time prefs 이전·미러·루트 옵션), Core.kt(Zones·Dday·SysTz·Prefs)
  android/src/crew/      crew 전용: CrewControlApiImpl, ShipTimeController(apply), FlavorBridge(적용 전략),
                         AdbPriv·ShipAdbManager(ADB), WirelessAdb(Boot·Wi-Fi·KeepAlive), PairingService,
                         Priv/RootPriv(루트), ShipAdminReceiver + res/xml/device_admin.xml(Device Owner), CrewPrefs
  android/src/store/     store: FlavorBridge 빈 훅뿐 (ADB·보안 설정 권한·Sentry 없음)
  ios/Classes/           Swift 플러그인: HostDeviceApi(시간대·설정 열기) + 시간대 이벤트(NSSystemTimeZoneDidChange)
ios/DorosWidget/                       WidgetKit 확장 (iOS 17+): 작게·중간(±1시간 버튼)·잠금화면, App Group 스냅샷을 그리기만
android/app/src/main/.../ShipTimeWidget.kt   위젯 Provider: Dart 스냅샷을 RemoteViews 로 그리기 + 자정 갱신
android/app/src/crewDebug/.../DebugCommandReceiver.kt   crew debug 전용 에뮬레이터 테스트 훅
integration_test/                      기기에서 도는 Flutter 통합 테스트
test/                                  Dart 단위 테스트 (Dart·Kotlin 공통 벡터 test/fixtures/time_dday_vectors.json 포함)
tool/emulator_test.sh                  에뮬레이터 시나리오 테스트 (실제 시스템 시간대 변경)
tool/check_store_apk.sh                store APK 에 crew·Sentry 코드가 없는지 검사
```

- **위젯 버튼**은 `doros://widget/adjust?delta=±60/±30` 을 `home_widget` 백그라운드 콜백으로 보내고, Dart(`ShipTimeService`)가 앱이 꺼져 있어도 처리합니다.
  업데이트 후 앱을 아직 한 번도 열지 않았다면 버튼이 앱을 엽니다 (열면 콜백이 등록됩니다).
- **폴링 없음**: 기기 시간대 변경·crew 연결 상태·Wi-Fi(`connectivity_plus`)·설정 변경은 모두 스트림으로 받습니다.
- **기존 사용자 값**: 첫 실행 때 예전 네이티브 `ship_time` 설정을 한 번 옮깁니다. 이후에도 Dart 가 값을 `ship_time` 에 비춰 두어, 앱이 꺼진 상태의 crew 재연결(적용 대기)과 스냅샷이 없을 때의 위젯이 같은 값을 봅니다.

## 시스템 시간대 변경 전략 (crew)

순서대로 시도하고, 각 단계가 끝날 때마다 `persist.sys.timezone`을 읽어 **실제로 바뀌었는지 검증**합니다.

| # | 방법 | 주체 | 비고 |
|---|------|------|------|
| 0 | `DevicePolicyManager.setTimeZone` | Device Owner | 공식 API (Android 9+), 선택 사항 |
| 1 | `cmd time_zone_detector suggest_manual_time_zone --zone_id` | **ADB** / Root | Android 12+ |
| 2 | `service call alarm <code> s16 <zone>` | **ADB** / Root | 트랜잭션 코드는 런타임 조회 |
| 3 | `setprop persist.sys.timezone` + 브로드캐스트 | Root | 최후 수단 |

적용하기 전에 자동 시간대를 끕니다 (`cmd time_zone_detector set_auto_detection_enabled false`, `settings put global auto_time_zone 0`).
자동 시간대가 켜져 있으면 네트워크/GPS가 다시 덮어쓰기 때문입니다.

어느 단계에서 실패했는지는 앱의 **진단 기록**(설정 › 진단 기록)에 남습니다. 진단 로그는 이 기기에만 저장되고 밖으로 보내지 않습니다.

## 친구 폰 설정 (crew, 무선 디버깅)

1. 설정 > 휴대전화 정보 > 소프트웨어 정보 > **빌드번호 7번 탭** → 개발자 옵션 활성화
2. **Wi-Fi에 연결한 상태에서** 개발자 옵션 > **무선 디버깅** 켜기 → **"이 네트워크에서 항상 허용"** 체크
3. 도로스 앱 > 설정 탭 > 시간대 > **페어링** → 앱이 무선 디버깅 화면을 엽니다
4. **"페어링 코드로 기기 페어링"** 을 누르고, 화면에 뜬 6자리 코드를 **알림을 내려 "코드 입력"** 에 넣습니다
   (설정 화면을 벗어나지 않아도 됩니다. 포트는 앱이 자동으로 찾습니다)
5. 홈 화면 길게 누르기 > 위젯 > 도로스 추가

알림 권한을 거부했다면 "코드 직접 입력"으로 포트와 코드를 앱에 입력할 수 있습니다.

### 재부팅 후 자동 복구

첫 연결에 성공하면 앱이 그 ADB 권한으로 자기 자신에게 `WRITE_SECURE_SETTINGS`를 부여합니다(PC 불필요).
그 뒤로는 다음과 같이 동작합니다.

- 부팅 후, 그리고 **Wi-Fi가 다시 연결될 때마다** 앱이 무선 디버깅을 직접 켜고 다시 연결합니다 (`WifiAvailableReceiver`). 인터넷이 안 되는 선내 Wi-Fi에서도 동작하고, Wi-Fi가 있는 동안에는 30분마다 연결을 점검합니다.
- 연결이 없을 때 바꾼 시간은 **"적용 대기"** 로 저장했다가, 다시 연결되면 자동으로 적용합니다.
- 12시간마다 한 번 접속해 둡니다 (`AdbKeepAliveJob`). 시스템은 7일 동안 접속이 없는 키를 지우기 때문입니다 (`adb_allowed_connection_time` 기본값).
- 설정 탭의 **"무선 디버깅 자동 켜기"** 로 끌 수 있습니다.
- **연결 해제** 때 "보안 설정 권한도 돌려주기"를 고르면 `pm revoke … WRITE_SECURE_SETTINGS` 까지 합니다.

조건 (AOSP `AdbDebuggingManager` 동작):
- 무선 디버깅은 Wi-Fi에서만 켜집니다. **Wi-Fi가 꺼지거나 끊기거나 다른 AP로 옮기면 시스템이 강제로 끕니다.**
- "항상 허용"은 **AP(BSSID)마다** 저장됩니다. 선내처럼 AP가 여러 대면 처음 붙는 AP에서 뜨는 확인 창에서 "항상 허용"을 한 번씩 눌러야 합니다 (페어링은 다시 할 필요 없음).

> 자동 켜기를 쓰면 신뢰한 Wi-Fi에서 무선 디버깅이 켜진 상태로 유지됩니다. 페어링된 키가 있어야 접속할 수 있지만, 원하지 않으면 스위치로 끄세요.
> ADB 키 파일과 앱 설정은 기기 백업에서 제외됩니다.

### Wi-Fi 없이도 동작 (실험, 기본 꺼짐)

선내 Wi-Fi가 끊기거나 데이터 로밍·eSIM으로 바뀌면 무선 디버깅이 꺼져서 시간대를 바꿀 수 없습니다. 이 옵션은 **기본 꺼짐**이고, 켤 때 경고 창에서 확인을 받습니다. 켜면 다음과 같이 동작합니다.

1. ADB에 연결되면 **USB 디버깅을 켜고**(`adb_enabled=1`) adbd를 **TCP 5555**로도 띄웁니다 (`tcpip:5555`).
   시스템(`AdbService`)은 USB·무선 디버깅이 **둘 다** 꺼질 때만 adbd를 멈추므로, Wi-Fi가 끊겨도 adbd는 살아 있습니다.
2. 이후에는 `127.0.0.1:5555`(루프백)로 먼저 접속합니다. Wi-Fi가 없어도 됩니다. 인증은 페어링한 키를 그대로 씁니다.

제약과 주의:
- **5555 대기는 재부팅하면 풀립니다.** 재부팅 후에는 Wi-Fi에서 한 번 다시 연결돼야 합니다 (자동). USB 디버깅은 스위치를 끌 때까지 켜져 있습니다.
- **5555 포트는 모든 네트워크에 열립니다** (`service.adb.listen_addrs`는 shell이 설정할 수 없어 루프백 전용으로 만들 수 없음).
  처음 보는 기기가 접속하면 허용 창이 뜨므로 모르는 요청은 거부하세요. **이미 "항상 허용"한 PC는 창 없이 접속할 수 있습니다.**
- USB 디버깅이 켜져 있으면 일부 금융 앱이 실행을 거부할 수 있습니다. 스위치를 끄면 5555 대기를 해제하고, 앱이 켰던 USB 디버깅도 끕니다.

### (선택) 루트

루팅된 기기는 설정 탭의 "루트(su) 사용"을 켜면 ADB 가 없을 때 `su` 로 적용합니다.

### (선택) Device Owner — 공장초기화된 기기 / 계정이 없는 기기 전용

```bash
adb shell dpm set-device-owner com.rimzi.doros.crew/com.rimzi.doros.ShipAdminReceiver
```

구글 계정이 있으면 등록할 수 없습니다. 이 앱의 기본 경로는 **무선 디버깅**입니다.

## 빌드

```bash
flutter pub get
flutter build apk --release --flavor crew     # → build/app/outputs/flutter-apk/app-crew-release.apk
flutter build apk --release --flavor store    # → app-store-release.apk
bash tool/check_store_apk.sh build/app/outputs/flutter-apk/app-store-release.apk
```

- release 빌드는 debug 키로 서명돼 있어서 바로 설치할 수 있습니다 (Play 스토어용은 별도 keystore 필요).
- `libadb-android`는 JitPack에서 받습니다 (`android/build.gradle.kts`에 jitpack 저장소). crew 에만 들어갑니다.
- 네이티브 계약을 바꾸면 `dart run pigeon --input pigeons/doros_platform.dart` 로 다시 생성합니다.

### 검증

```bash
flutter analyze                                              # 0건
flutter test                                                 # Dart 단위 테스트
(cd android && ./gradlew testCrewDebugUnitTest testStoreDebugUnitTest)   # Kotlin 공통 벡터 테스트
flutter build apk --debug --flavor crew
flutter build apk --debug --flavor store
bash tool/check_store_apk.sh                                 # store APK 에 ADB·WRITE_SECURE_SETTINGS·루트·Device Owner·Sentry 없음
SKIP_CONNECT=1 tool/emulator_test.sh                         # 에뮬레이터 API 33·35 시간대 시나리오
```

### iOS (17.0 이상)

```bash
flutter build ios --debug --no-codesign      # 기기용 빌드 확인
flutter run -d "iPhone 15 Pro"               # 시뮬레이터 실행
```

- `flutter build ios --simulator`는 Flutter 3.38 + Xcode 27 조합에서 실패합니다. 시뮬레이터는 `flutter run`을 쓰세요.
- iOS 는 기기 시간대를 바꿀 수 없어 store 와 같이 설정 안내(GuideDevicePlatform)로 동작합니다. 기기 시간대 변경은 `NSSystemTimeZoneDidChange` 이벤트로 바로 반영합니다.
- **위젯 (WidgetKit, `ios/DorosWidget/`)**: 작게(선박 시계·UTC 오프셋·디데이/기기 오프셋), 중간(+ 기기와 같음/다름 상태 · `−1시간`/`+1시간` 버튼),
  잠금화면 원형·직사각형·한 줄. 앱과 위젯은 App Group `group.com.rimzi.doros` 로 Dart 스냅샷을 나눠 씁니다.
  버튼은 Android 와 같은 `doros://widget/adjust?delta=±60` 을 `home_widget` 백그라운드 콜백으로 보내 Dart 가 처리합니다. 앱을 한 번 열어야 콜백이 등록됩니다.
- 실기기 설치·TestFlight 에는 App Groups 를 쓸 수 있는 Apple Developer 팀 서명이 필요합니다.

## 오류 보고 (Crashlytics)

크래시와 치명 오류만 `firebase_crashlytics` 로 보냅니다 (store 포함). 시간대·위치·상태 같은 값은 넣지 않고, 6자리 코드·토큰은 가립니다.
`android/app/google-services.json` 이 없으면 Crashlytics 는 조용히 꺼지고 앱 동작은 그대로입니다. 이 파일은 git 에 올리지 않습니다.
예전 Sentry(DSN) 전송은 없앴습니다. 진단 기록(설정 › 진단 기록)은 기기에만 남습니다.

## 에뮬레이터 테스트

```bash
SKIP_CONNECT=1 tool/emulator_test.sh          # 기본: API 33, 35 (crew debug APK)
KEEP_EMULATOR=1 tool/emulator_test.sh 35
RUN_INTEGRATION=1 SKIP_CONNECT=1 tool/emulator_test.sh   # 시나리오 뒤에 integration_test/ 도 실행
flutter test integration_test --flavor crew -d emulator-5554   # 통합 테스트만
```

`google_apis` 이미지 에뮬레이터에서는 스크립트가 `adb root`를 실행합니다. 그러면 adbd가 `:5555`에서 인증 없이(`ro.adb.secure=0`) 대기하므로,
앱의 ADB 경로가 페어링 없이 자동으로 연결되어 **실제 ADB 경로**로 검증합니다.
Play Store 이미지나 실기기에서는 앱에서 직접 ADB를 연결한 뒤 Enter를 누르세요 (`SKIP_CONNECT=1`이면 이 단계를 건너뜁니다).
API 30 에뮬레이터는 adbd가 TCP 포트를 열지 않아 자동 연결이 되지 않습니다. 그래서 기본 대상에서 뺐습니다 (Android 11은 실기기에서 확인하세요).

두 가지 테스트가 나눠 맡습니다.
- **`tool/emulator_test.sh` + `DebugCommandReceiver`** (crew **debug** 빌드에만 있음, store·release 에는 없음): adb 브로드캐스트만으로 24개 시나리오(±1h·±30m·상한/하한·30분 시간대·표시 전용·자동 시간대 꺼짐)를 헤드리스로 빠르게 돌리고, 매 단계 실제 `persist.sys.timezone` 을 확인합니다.
  적용은 앱과 같은 crew 네이티브 코드(`ShipTimeController` → `FlavorBridge.applySystemZone`)를 씁니다.
- **`integration_test/`**: 위젯 ± 버튼의 Dart 경로(`handleWidgetUri` → `ShipTimeService`)를 실제 `shared_preferences`·`home_widget` 저장소로, 플랫폼 채널(Pigeon `HostDeviceApi`)을 실제 기기에서 확인합니다.
  `--dart-define=DOROS_IT_APPLY=true` 를 주면 crew 의 실제 `CrewControlApi.apply` 로 기기 시간대까지 바꿔 봅니다.

`DebugCommandReceiver` 를 integration_test 로 완전히 옮기지 않은 이유: integration_test 는 실행할 때마다 테스트 APK 를 다시 빌드·설치해야 하고,
에뮬레이터 adbd 연결·자동 시간대·`persist.sys.timezone` 확인을 셸에서 단계마다 섞어 보는 지금 시나리오(API 33·35 24/24)를 그대로 재현하기 어렵습니다.
그래서 훅은 crew debug 에만 남기고, Dart 쪽 경로는 integration_test 로 따로 검증합니다.

알림 페어링과 자동 복구는 아래 debug 명령으로 수동 확인합니다 (실제 재부팅·제조사별 알림 UI는 실기기에서 확인 필요).

```bash
# crew debug 훅: 결과를 logcat 한 줄(RESULT ...)로 남김
CMD() { adb shell am broadcast -f 268435488 \
          -n com.rimzi.doros.crew/com.rimzi.doros.DebugCommandReceiver \
          -a com.rimzi.doros.crew.debug.CMD --es id 1 "$@"; }
CMD --es cmd plus                         # +1h  (minus, plus30, minus30, reapply, state, sync_on, sync_off)
CMD --es cmd set --ei offset 9            # UTC+9 지정
CMD --es cmd set --ei offset_min 330      # UTC+5:30 지정 (분 단위)
CMD --es cmd pair_start                   # 알림 페어링 시작 (앱이 화면에 떠 있을 때)
CMD --es cmd pair_code --es code 123456   # 알림 입력칸과 같은 경로로 코드 제출
CMD --es cmd boot                         # 부팅 시와 같이 Wi-Fi 감시 등록 (Wi-Fi 가 있으면 바로 재연결)
CMD --es cmd reconnect                    # Wi-Fi 연결 시와 같은 재연결 + 적용 대기 처리를 바로 실행
CMD --es cmd tcp_on                       # Wi-Fi 없이도 동작 켜기 (USB 디버깅 + tcpip:5555)  (tcp_off: 끄기)
adb logcat -s ShipTime
```
