/// 유료 예정 기능 (decisions.md 「수익 모델」·「설계 질문 답변」).
/// 1.5단계는 지인 테스트라 [kEntitlementsTestingUnlocked] 로 잠그지 않는다.
/// 실제 구매(`in_app_purchase`)는 '이후' 단계 — 그때 [Entitlements.owned] 를 채운다.
enum PaidFeature {
  /// 디데이 2개 이상
  multipleDdays,

  /// 반복 당직 스케줄
  watchSchedules,

  /// 그룹 인원 3명 초과 (3단계, 상한은 아직 정하지 않음)
  groupExpansion,
}

/// 테스트 기간 잠금 해제. `--dart-define=DOROS_LOCK_PAID_FEATURES=true` 로 잠금 상태를 미리 볼 수 있다.
const bool kEntitlementsTestingUnlocked =
    !bool.fromEnvironment('DOROS_LOCK_PAID_FEATURES');

/// 무료 디데이 개수
const int kFreeDdayLimit = 1;

/// 무료 그룹 인원 (decisions.md: v1 무료 그룹당 3명)
const int kFreeGroupMemberLimit = 3;

/// 이 기기에서 쓸 수 있는 기능. 순수 Dart — Riverpod 은 `entitlementsProvider` 가 감싼다.
final class Entitlements {
  const Entitlements({
    this.testingUnlocked = kEntitlementsTestingUnlocked,
    this.owned = const {},
  });

  /// 모두 잠근 상태 (테스트·미리보기)
  static const locked = Entitlements(testingUnlocked: false);

  /// 테스트 기간 잠금 해제
  final bool testingUnlocked;

  /// 구매한 기능
  final Set<PaidFeature> owned;

  /// 테스트 기간에 풀어 주는 기능. 그룹 인원은 서버 규칙이 걸려 있어 풀지 않는다 (무료 3명 유지).
  static const testingUnlocks = {
    PaidFeature.multipleDdays,
    PaidFeature.watchSchedules,
  };

  bool has(PaidFeature f) =>
      owned.contains(f) || (testingUnlocked && testingUnlocks.contains(f));

  /// 디데이 최대 개수 (null = 제한 없음)
  int? get ddayLimit => has(PaidFeature.multipleDdays) ? null : kFreeDdayLimit;

  /// 지금 [current] 개 있을 때 하나 더 만들 수 있는지
  bool canAddDday(int current) {
    final limit = ddayLimit;
    return limit == null || current < limit;
  }

  /// 반복 당직은 기능 자체가 유료 예정 (개수 제한 없음)
  bool get canUseWatchSchedules => has(PaidFeature.watchSchedules);

  bool canAddWatchSchedule(int current) => canUseWatchSchedules;

  /// 그룹 최대 인원. 확장을 샀으면 null (상한은 3단계 서버 규칙이 정한다)
  int? get groupMemberLimit =>
      has(PaidFeature.groupExpansion) ? null : kFreeGroupMemberLimit;

  bool canAddGroupMember(int current) {
    final limit = groupMemberLimit;
    return limit == null || current < limit;
  }

  @override
  bool operator ==(Object other) =>
      other is Entitlements &&
      other.testingUnlocked == testingUnlocked &&
      other.owned.length == owned.length &&
      other.owned.containsAll(owned);

  @override
  int get hashCode =>
      Object.hash(testingUnlocked, Object.hashAllUnordered(owned));
}
