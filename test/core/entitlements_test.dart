import 'package:doros/core/entitlements/entitlements.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Entitlements', () {
    test('테스트 기간 기본값은 잠금 해제 (DOROS_LOCK_PAID_FEATURES 없음)', () {
      expect(kEntitlementsTestingUnlocked, isTrue);
      const e = Entitlements();
      expect(e.testingUnlocked, isTrue);
      expect(e.has(PaidFeature.multipleDdays), isTrue);
      expect(e.canAddDday(10), isTrue);
      expect(e.ddayLimit, isNull);
      expect(e.canUseWatchSchedules, isTrue);
      expect(e.canAddWatchSchedule(5), isTrue);
    });

    test('잠김: 디데이 1개 · 반복 당직 없음', () {
      const e = Entitlements.locked;
      expect(e.ddayLimit, kFreeDdayLimit);
      expect(e.canAddDday(0), isTrue);
      expect(e.canAddDday(1), isFalse);
      expect(e.canUseWatchSchedules, isFalse);
      expect(e.canAddWatchSchedule(0), isFalse);
    });

    test('그룹은 테스트 해제와 상관없이 무료 3명 (3명 넘는 그룹 대비)', () {
      for (final e in const [Entitlements(), Entitlements.locked]) {
        expect(e.groupMemberLimit, kFreeGroupMemberLimit);
        expect(e.canAddGroupMember(2), isTrue);
        expect(e.canAddGroupMember(3), isFalse);
      }
      const paid = Entitlements(
          testingUnlocked: false, owned: {PaidFeature.groupExpansion});
      expect(paid.groupMemberLimit, isNull);
      expect(paid.canAddGroupMember(10), isTrue);
    });

    test('구매한 기능은 잠금과 상관없이 열린다', () {
      const e = Entitlements(
          testingUnlocked: false, owned: {PaidFeature.multipleDdays});
      expect(e.canAddDday(3), isTrue);
      expect(e.canUseWatchSchedules, isFalse);
      expect(
          e,
          const Entitlements(
              testingUnlocked: false, owned: {PaidFeature.multipleDdays}));
    });
  });
}
