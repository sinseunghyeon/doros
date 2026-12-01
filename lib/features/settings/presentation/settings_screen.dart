import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../device_tz/presentation/city_table_screen.dart';
import '../../device_tz/presentation/manual_guide_screen.dart';
import '../../onboarding/domain/user_role.dart';
import 'crew_device_section.dart';
import 'diagnostic_log_screen.dart';
import 'settings_view_model.dart';

/// 설정 탭 (목업 `settings`). 큰 제목 · 시간대(crew: 자동 변경 상태 / store·iOS: 직접 변경 안내) ·
/// 위젯 불투명도 · 더 보기(진단 기록 · 계정과 데이터 · 고급 설정).
/// 진단 기록은 탭 안(중첩 네비게이터)으로, 나머지 하위 화면은 탭바 없이 전체 화면으로 연다.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// 슬라이더를 끄는 동안의 값. 손을 떼면 저장하고 null 로 돌린다.
  int? _opacityDrag;

  void _pushRoot(Route<void> r) =>
      Navigator.of(context, rootNavigator: true).push(r);

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(settingsViewModelProvider);
    final vm = ref.read(settingsViewModelProvider.notifier);
    final role = ref.watch(roleProvider);
    final caps = ref.watch(capabilitiesProvider);
    final c = context.doros;
    final s = ui.snapshot;
    final offset = s?.offsetMinutes;
    final family = role == UserRole.family;
    final crew = caps.deviceTzControl;
    var first = true;
    SectionHeader sh(String t) {
      final top = first ? 12.0 : 28.0;
      first = false;
      return SectionHeader(t, padding: EdgeInsets.fromLTRB(24, top, 24, 8));
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: ListView(
        key: const ValueKey('settings-list'),
        padding: const EdgeInsets.only(bottom: DorosSpace.s24),
        children: [
          // 목업 settings 의 큰 제목 자리 (위 3 · 아래 7, 목업 픽셀 측정값)
          const LargeTitle('설정', padding: EdgeInsets.fromLTRB(24, 3, 24, 7)),
          if (!family) ...[
            if (crew) ...[
              sh('시간대 자동 변경'),
              const CrewDeviceSection(),
            ] else ...[
              sh('시간대'),
              DorosRow(
                key: const ValueKey('settings-guide'),
                title: '기기 시간대 맞추는 방법',
                subtitle: offset == null
                    ? '설정 앱에서 도시를 골라 기기 시계를 맞춰요'
                    : '${offsetLabel(offset)}이면 '
                        '‘${representativeCity(offset) ?? '같은 시간대 도시'}’를 골라요',
                trailing: const RowChevron(),
                onTap: () => _pushRoot(ManualGuideScreen.route()),
              ),
              DorosRow(
                key: const ValueKey('settings-cities'),
                title: '시간대별 추천 도시',
                subtitle: '서머타임이 없는 도시만 모았어요',
                trailing: const RowChevron(),
                onTap: () => _pushRoot(CityTableScreen.route()),
              ),
              if (caps.platform != 'ios')
                DorosRow(
                  key: const ValueKey('settings-date-settings'),
                  title: '날짜·시간 설정 열기',
                  subtitle: '시간대를 직접 바꾸거나 자동 시간대를 끌 때',
                  trailing:
                      DorosIcon(DorosIcons.open, size: 20, color: c.text3),
                  onTap: vm.openDateSettings,
                ),
            ],
            if (s != null) ...[
              sh('위젯'),
              ..._opacity(ui, vm, s.widgetOpacity),
            ],
          ],
          sh('더 보기'),
          DorosRow(
            key: const ValueKey('settings-log'),
            title: '진단 기록',
            subtitle: '문제가 생겼을 때 복사해서 보내기',
            trailing: const RowChevron(),
            onTap: () =>
                Navigator.of(context).push(DiagnosticLogScreen.route()),
          ),
          DorosRow(
            key: const ValueKey('settings-account'),
            title: '계정과 데이터',
            subtitle: '역할 바꾸기',
            trailing: const RowChevron(),
            onTap: () => _pushRoot(AccountScreen.route()),
          ),
          if (!family && crew)
            DorosRow(
              key: const ValueKey('settings-advanced'),
              title: '고급 설정',
              subtitle: '무선 디버깅 포트, 기기 관리자, 루트 권한',
              trailing: const RowChevron(),
              onTap: () => _pushRoot(AdvancedSettingsScreen.route()),
            ),
        ],
      ),
    );
  }

  List<Widget> _opacity(SettingsUiState ui, SettingsViewModel vm, int saved) {
    final c = context.doros;
    final v = _opacityDrag ?? saved;
    return [
      DorosRow(
        title: '배경 불투명도',
        minHeight: 40,
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        trailing: Text('$v%',
            key: const ValueKey('opacity-value'),
            style: DorosType.body
                .copyWith(color: c.text2, fontFeatures: DorosType.tnum)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: DorosSlider(
          key: const ValueKey('opacity-slider'),
          value: v,
          step: 5,
          semanticLabel: '위젯 배경 불투명도',
          onChanged: ui.busy ? null : (x) => setState(() => _opacityDrag = x),
          // 드래그 중 busy 가 켜져도 손을 떼면 항상 드래그 상태를 해제한다
          onChangeEnd: (x) async {
            await vm.setWidgetOpacity(x);
            if (mounted) setState(() => _opacityDrag = null);
          },
        ),
      ),
    ];
  }
}

/// .slider: 높이 44 (목업 렌더에선 자리 34 + 손잡이 넘침) · 트랙 16 r8 surface-sunk · 채움 accent (r 8 2 2 8) · 손잡이 4×44 (채움 끝 +6).
class DorosSlider extends StatelessWidget {
  const DorosSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.step = 1,
    this.semanticLabel,
  });

  /// 0–100
  final int value;
  final ValueChanged<int>? onChanged;
  final ValueChanged<int>? onChangeEnd;
  final int step;
  final String? semanticLabel;

  int _at(double dx, double w) {
    final raw = (dx / w * 100).clamp(0, 100);
    return ((raw / step).round() * step).clamp(0, 100).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final enabled = onChanged != null;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      int? last;
      void upd(double dx) {
        last = _at(dx, w);
        onChanged?.call(last!);
      }

      void end() {
        final v = last ?? value;
        last = null;
        onChangeEnd?.call(v);
      }

      final f = value / 100;
      return Semantics(
        label: semanticLabel,
        value: '$value%',
        slider: true,
        increasedValue: '${(value + step).clamp(0, 100)}%',
        decreasedValue: '${(value - step).clamp(0, 100)}%',
        onIncrease: enabled
            ? () {
                final v = (value + step).clamp(0, 100);
                onChanged!(v);
                onChangeEnd?.call(v);
              }
            : null,
        onDecrease: enabled
            ? () {
                final v = (value - step).clamp(0, 100);
                onChanged!(v);
                onChangeEnd?.call(v);
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: enabled
              ? (d) {
                  upd(d.localPosition.dx);
                  end();
                }
              : null,
          onHorizontalDragStart:
              enabled ? (d) => upd(d.localPosition.dx) : null,
          onHorizontalDragUpdate:
              enabled ? (d) => upd(d.localPosition.dx) : null,
          onHorizontalDragEnd: enabled ? (_) => end() : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.5,
            // 목업 렌더 기준: 자리 34, 손잡이 44 는 위아래로 5씩 넘친다
            child: SizedBox(
              height: 34,
              width: w,
              child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                        height: 16,
                        decoration: BoxDecoration(
                            color: c.surfaceSunk,
                            borderRadius: BorderRadius.circular(8))),
                    Container(
                        width: w * f,
                        height: 16,
                        decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(8),
                                right: Radius.circular(2)))),
                    Positioned(
                      left: (w * f + 6).clamp(0, w - 4),
                      top: -5,
                      child: Container(
                          width: 4,
                          height: 44,
                          decoration: BoxDecoration(
                              color: c.accent,
                              borderRadius: BorderRadius.circular(2))),
                    ),
                  ]),
            ),
          ),
        ),
      );
    });
  }
}

/// 설정 › 계정과 데이터 (목업 `settings-account`의 Phase 1.5 부분: 이 계정 안내 + 역할).
/// 그룹·표시 이름·삭제는 Phase 3 에서 연다.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
      builder: (_) => const AccountScreen(),
      settings: const RouteSettings(name: '/settings/account'));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final role = ref.watch(roleProvider) ?? UserRole.navigator;
    final nav = role == UserRole.navigator;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: const DorosAppBar(title: '계정과 데이터'),
      body: ListView(children: [
        const SectionHeader('이 계정',
            muted: true, padding: EdgeInsets.fromLTRB(24, 8, 24, 6)),
        DorosRow(
          crossAxisAlignment: CrossAxisAlignment.start,
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
          leading: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: DorosIcon(DorosIcons.id, size: 20, color: c.text2),
          ),
          title: '로그인 없이 이 기기에서만 쓰고 있어요',
          subtitle: '시간대와 일정은 이 휴대전화에만 저장돼요. 그룹과 계정은 곧 지원해요.',
        ),
        const SectionHeader('역할',
            muted: true, padding: EdgeInsets.fromLTRB(24, 24, 24, 6)),
        DorosRow(
          key: const ValueKey('settings-role'),
          crossAxisAlignment: CrossAxisAlignment.start,
          title: '나는 ${role.label}',
          subtitle: nav
              ? '가족·친구로 바꾸면 일정 탭이 사라지고, 공유받은 일정만 홈에 보여요'
              : '항해사로 바꾸면 일정 탭이 생기고, 선박 시간을 직접 바꿀 수 있어요',
          trailing: Padding(
            padding: const EdgeInsets.only(top: 15),
            child: LabelLink('바꾸기',
                onTap: () => showRoleSwitchSheet(context, ref)),
          ),
          onTap: () => showRoleSwitchSheet(context, ref),
        ),
        const SizedBox(height: 32),
      ]),
    );
  }
}

/// 설정 › 고급 설정: 무선 디버깅 연결 상세 · 페어링 · 해제 · 루트 (crew 전용).
class AdvancedSettingsScreen extends StatelessWidget {
  const AdvancedSettingsScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
      builder: (_) => const AdvancedSettingsScreen(),
      settings: const RouteSettings(name: '/settings/advanced'));

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.doros.bg,
        appBar: const DorosAppBar(title: '고급 설정'),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: const [CrewDeviceSection(mode: CrewSectionMode.advanced)],
        ),
      );
}

/// 역할 바꾸기 확인 시트 (목업 `settings-role-confirm`). 지금과 다른 역할로 바꾼다.
/// 고른 역할은 SettingsRepository 에 저장되고 탭 구성이 바뀐다.
Future<void> showRoleSwitchSheet(BuildContext context, WidgetRef ref) async {
  final current = ref.read(roleProvider) ?? UserRole.navigator;
  final target =
      current == UserRole.navigator ? UserRole.family : UserRole.navigator;
  final toFamily = target == UserRole.family;
  final ok = await DorosSheet.show<bool>(
    context,
    builder: (ctx) => DorosSheet(
      key: const ValueKey('role-confirm'),
      icon: DorosIcons.people,
      title: toFamily ? '가족·친구로 바꿀까요?' : '항해사로 바꿀까요?',
      body: toFamily
          ? '일정 탭이 사라지고 공유받은 일정만 홈에 보여요.'
          : '일정 탭이 생기고 선박 시간을 직접 바꿀 수 있어요.',
      note: '저장한 시간대와 일정은 그대로 남아요.',
      primaryLabel: '바꾸기',
      onPrimary: () => Navigator.pop(ctx, true),
      secondaryLabel: '취소',
      onSecondary: () => Navigator.pop(ctx, false),
      footnote: toFamily ? '나중에 다시 항해사로 바꿀 수 있어요.' : '나중에 다시 가족·친구로 바꿀 수 있어요.',
    ),
  );
  if (ok != true) return;
  await ref.read(roleProvider.notifier).select(target);
  ref.read(currentTabProvider.notifier).select(AppTab.settings);
  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
  }
}
