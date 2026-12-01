import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../domain/user_role.dart';

/// 처음 실행 시 역할 고르기 (목업 `onboard-role` / `ios-onboard-role`).
/// 라디오 두 개 + 미리보기, 아래 '계속'. 나중에 설정 › 계정과 데이터에서 바꿀 수 있다.
class RoleSelectScreen extends ConsumerStatefulWidget {
  const RoleSelectScreen({super.key});

  @override
  ConsumerState<RoleSelectScreen> createState() => _RoleSelectScreenState();
}

class _RoleSelectScreenState extends ConsumerState<RoleSelectScreen> {
  UserRole _picked = UserRole.navigator;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final ios = ref.watch(capabilitiesProvider).platform == 'ios';
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        bottom: false,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                // .hd2: 위 48 (iOS 40) · 좌우 24
                Padding(
                  padding: EdgeInsets.fromLTRB(24, ios ? 40 : 48, 24, 0),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('도로스를 누가 쓰나요?',
                            key: const ValueKey('role-title'),
                            style: DorosType.headline.copyWith(color: c.text)),
                        const SizedBox(height: 10),
                        Text('고른 대로 첫 화면이 달라져요. 나중에 설정에서 바꿀 수 있어요.',
                            style: DorosType.body.copyWith(color: c.text2)),
                      ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Column(children: [
                    const Hairline(),
                    for (final r in UserRole.values)
                      _RoleOption(
                        role: r,
                        ios: ios,
                        selected: r == _picked,
                        onTap: () => setState(() => _picked = r),
                      ),
                  ]),
                ),
              ],
            ),
          ),
          DorosFooter(children: [
            DorosButton('계속',
                key: const ValueKey('role-continue'),
                large: true,
                onPressed: () =>
                    ref.read(roleProvider.notifier).select(_picked)),
            Text('로그인 없이 시작해요 · 지인 테스트 버전',
                textAlign: TextAlign.center,
                style: DorosType.caption.copyWith(color: c.text3)),
          ]),
        ]),
      ),
    );
  }
}

/// .opt: 라디오 20 · 간격 16 · 위아래 20 · 아래 헤어라인. 제목 title-s, 설명 body text-2, 미리보기 34/36.
class _RoleOption extends ConsumerWidget {
  const _RoleOption(
      {required this.role,
      required this.ios,
      required this.selected,
      required this.onTap});
  final UserRole role;
  final bool ios;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    const big = TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 34,
        height: 36 / 34,
        fontWeight: FontWeight.w600,
        letterSpacing: -34 * 0.035,
        leadingDistribution: TextLeadingDistribution.even,
        fontFeatures: DorosType.tnum);
    final Widget preview;
    if (role == UserRole.navigator) {
      final offset = ref.watch(settingsRepositoryProvider).shipOffset();
      preview = ClockTicker(builder: (_) {
        final t = DateTime.fromMillisecondsSinceEpoch(ref.read(nowMsProvider)(),
                isUtc: true)
            .add(Duration(minutes: offset));
        return _pv([
          Text(fmtTime(t, sec: false), style: big.copyWith(color: c.text)),
          Text(offsetLabel(offset),
              style: DorosType.label
                  .copyWith(color: c.accent, fontFeatures: DorosType.tnum)),
          Text('· ${ios ? '시간대 안내' : '기기 시간대 바꾸기'} · 일정',
              style: DorosType.caption.copyWith(color: c.text3)),
        ]);
      });
    } else {
      // 가족 화면 모양을 보여 주는 예시 (실제 데이터 아님)
      preview = _pv([
        Text('02:03', style: big.copyWith(color: c.text2)),
        Text('민준', style: DorosType.label.copyWith(color: c.text2)),
        Text('· 휴식 · 06:00까지',
            style: DorosType.caption
                .copyWith(color: c.text3, fontFeatures: DorosType.tnum)),
      ]);
    }
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey('role-${role.storageKey}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration:
              BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: _Radio(on: selected),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('나는 ${role.label}',
                        style: DorosType.titleS.copyWith(color: c.text)),
                    const SizedBox(height: 4),
                    Text(role.description,
                        style: DorosType.body.copyWith(color: c.text2)),
                    const SizedBox(height: 14),
                    preview,
                  ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pv(List<Widget> parts) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 8,
        children: [
          for (final p in parts)
            Padding(
              padding: EdgeInsets.only(bottom: p == parts.first ? 0 : 4),
              child: p,
            ),
        ],
      );
}

/// .radio 20, 2px text-2 테두리 · 선택 accent + 안쪽 점
class _Radio extends StatelessWidget {
  const _Radio({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Container(
      width: 20,
      height: 20,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: on ? c.accent : c.text2, width: 2),
      ),
      child: on
          ? Container(
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: c.accent))
          : null,
    );
  }
}
