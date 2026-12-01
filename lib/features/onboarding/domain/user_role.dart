/// 이 기기 사용자의 역할 (decisions.md 「탭 구성」, 스펙 Round 2 `onboard-role`).
/// 순수 Dart — 저장은 `SettingsRepository.role()`.
enum UserRole {
  /// 항해사: 시간 / 사람 / 일정 / 설정 (4탭)
  navigator('navigator', '항해사', '배에서 선박 시간을 맞추고, 가족에게 내 시간과 상태를 알려요'),

  /// 가족·친구: 시간 / 사람 / 설정 (3탭). 일정은 항해사가 공유한 것만 홈에 보여요 (3단계)
  family('family', '가족·친구', '배에 있는 사람의 지금 시간과 상태를 봐요. 시간은 바꿀 수 없어요');

  const UserRole(this.storageKey, this.label, this.description);

  /// prefs 에 저장하는 값 (바꾸지 않는다)
  final String storageKey;
  final String label;
  final String description;

  static UserRole? fromStorage(String? key) {
    for (final r in values) {
      if (r.storageKey == key) return r;
    }
    return null;
  }

  /// 이 역할의 탭 순서
  List<AppTab> get tabs => switch (this) {
        UserRole.navigator => const [
            AppTab.time,
            AppTab.people,
            AppTab.schedule,
            AppTab.settings,
          ],
        UserRole.family => const [AppTab.time, AppTab.people, AppTab.settings],
      };
}

/// 하단 탭 (스펙 Round 2 「탭바」). '기록' 탭은 없어지고 설정 › 진단 기록으로 옮겼다.
enum AppTab {
  time('시간'),
  people('사람'),
  schedule('일정'),
  settings('설정');

  const AppTab(this.label);
  final String label;
}
