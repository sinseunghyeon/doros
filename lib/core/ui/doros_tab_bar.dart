import 'package:flutter/material.dart';

import '../../app/theme/doros_theme.dart';
import '../../features/onboarding/domain/user_role.dart';
import 'doros_icon.dart';

/// iOS·Android 공용 커스텀 탭바 (스펙 Round 2 「탭바」).
/// 배경 = 화면 배경, 위 헤어라인 1px, M3 알약 없음.
/// 선택: 채운 아이콘 · 라벨 600 · text 색 · 위쪽 가장자리 accent 20×2 막대. 기본: 선 아이콘 · 500 · text-2.
/// 배지는 8px warn 점 하나뿐 (사람 탭 '전송 대기 중', 3단계).
class DorosTabBar extends StatelessWidget {
  const DorosTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    this.badges = const {},
  });

  final List<AppTab> tabs;
  final AppTab selected;
  final ValueChanged<AppTab> onSelect;
  final Set<AppTab> badges;

  static const double height = 64;

  /// (기본 선 아이콘, 선택 채운 아이콘) — assets/icons/tab/*.svg
  static (DorosIconData, DorosIconData) iconsFor(AppTab t) => switch (t) {
        AppTab.time => (DorosIcons.tabTime, DorosIcons.tabTimeOn),
        AppTab.people => (DorosIcons.tabPeople, DorosIcons.tabPeopleOn),
        AppTab.schedule => (DorosIcons.tabDday, DorosIcons.tabDdayOn),
        AppTab.settings => (DorosIcons.tabSettings, DorosIcons.tabSettingsOn),
      };

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Material(
      color: c.bg,
      child: Container(
        // .tabs: 64 + 아래 여백(제스처 막대 16 / 안전 영역), 위 1px 헤어라인(inset), 좌우 8
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.line, width: 1)),
        ),
        padding: EdgeInsets.only(bottom: bottom, left: 8, right: 8),
        height: height + bottom,
        child: Row(children: [
          for (final t in tabs)
            Expanded(
              child: _TabItem(
                key: ValueKey('tab-${t.name}'),
                tab: t,
                selected: t == selected,
                badge: badges.contains(t),
                onTap: () => onSelect(t),
              ),
            ),
        ]),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    super.key,
    required this.tab,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final AppTab tab;
  final bool selected;
  final bool badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final (line, filled) = DorosTabBar.iconsFor(tab);
    final color = selected ? c.text : c.text2;
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DorosIcon(selected ? filled : line, size: 24, color: color),
                const SizedBox(height: 3),
                Text(
                  tab.label,
                  style: DorosType.tab.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ]),
            ),
            // 선택: 위쪽 가장자리 20×2 accent (아래 모서리 2), 헤어라인 위에 겹친다
            if (selected)
              Positioned(
                top: -1,
                child: Container(
                  key: const ValueKey('tab-indicator'),
                  width: 20,
                  height: 2,
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius:
                        const BorderRadius.vertical(bottom: Radius.circular(2)),
                  ),
                ),
              ),
            // 배지: 8px warn, 위 13 · 가운데+7, 1.5px 배경 테두리
            if (badge)
              Positioned(
                top: 13 - 1,
                left: 0,
                right: 0,
                child: Center(
                  child: Transform.translate(
                    offset: const Offset(7 + 4, 0),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          color: c.warn,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.bg, width: 1.5)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
