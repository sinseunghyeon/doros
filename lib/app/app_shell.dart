import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui/doros_tab_bar.dart';
import '../features/onboarding/domain/user_role.dart';
import '../features/onboarding/presentation/role_select_screen.dart';
import '../features/people/presentation/people_screen.dart';
import '../features/schedule/presentation/schedule_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/watch/presentation/family_time_screen.dart';
import '../features/watch/presentation/time_screen.dart';
import 'providers.dart';
import 'theme/doros_theme.dart';

/// 앱 셸 — 역할 게이트(처음 실행 시 역할 고르기) + 커스텀 하단 탭 + 스낵바/생명주기.
/// 탭 순서는 decisions.md: 항해사 시간/사람/일정/설정, 가족·친구 시간/사람/설정.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(shipStateProvider.notifier).refresh();
    }
  }

  void _onToast(ToastMsg? t) {
    if (t == null) return;
    // 빌드/라우트 전환 도중 스낵바를 띄우면 프레임워크 assertion 이 날 수 있어 다음 프레임으로 미룬다
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(t.msg),
          backgroundColor: t.error ? context.doros.error : null,
          behavior: SnackBarBehavior.floating,
        ));
    });
  }

  /// 설정 탭 안의 하위 화면(진단 기록)은 탭바를 유지하도록 중첩 네비게이터에 쌓는다.
  final _settingsNav = GlobalKey<NavigatorState>();

  Widget _page(AppTab tab, UserRole role, bool active) => switch (tab) {
        AppTab.time => role == UserRole.family
            ? const FamilyTimeScreen()
            : const TimeScreen(),
        AppTab.people => const PeopleScreen(),
        AppTab.schedule => const ScheduleScreen(),
        AppTab.settings => NavigatorPopHandler(
            enabled: active,
            onPopWithResult: (_) => _settingsNav.currentState?.maybePop(),
            child: Navigator(
              key: _settingsNav,
              onGenerateRoute: (s) => MaterialPageRoute(
                  settings: const RouteSettings(name: '/settings'),
                  builder: (_) => const SettingsScreen()),
            ),
          ),
      };

  @override
  Widget build(BuildContext context) {
    ref.listen<ToastMsg?>(toastProvider, (_, next) => _onToast(next));
    final role = ref.watch(roleProvider);
    if (role == null) return const RoleSelectScreen();
    final tabs = role.tabs;
    var current = ref.watch(currentTabProvider);
    // 역할이 바뀌어 지금 탭이 없어지면(가족·친구의 일정) 첫 탭으로
    if (!tabs.contains(current)) current = tabs.first;
    final index = tabs.indexOf(current);
    return Scaffold(
      backgroundColor: context.doros.bg,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: index,
          children: [for (final t in tabs) _page(t, role, t == current)],
        ),
      ),
      bottomNavigationBar: DorosTabBar(
        tabs: tabs,
        selected: current,
        onSelect: (t) {
          // 설정 탭을 다시 누르면 첫 화면으로
          if (t == AppTab.settings && current == AppTab.settings) {
            _settingsNav.currentState?.popUntil((r) => r.isFirst);
          }
          ref.read(currentTabProvider.notifier).select(t);
        },
      ),
    );
  }
}
