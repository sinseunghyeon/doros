import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/doros_theme.dart';
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../core/ship/ship_snapshot.dart';
import '../../../platform/device_platform.dart';
import 'settings_view_model.dart';

/// 설정 › 시간대 자동 변경 (crew 전용, `capabilities.deviceTzControl`): ADB 연결/권한 상태 + 옵션.
/// 페어링은 알림 입력(crew 페어링 서비스)이 기본이고, 직접 입력 다이얼로그는 대체 수단이다.
/// ADB·Device Owner·su 같은 개발자 용어는 이 섹션 안에만 둔다.
enum CrewSectionMode {
  /// 설정 첫 화면 (목업 `settings`): 상태 한 줄 + 버튼 + 스위치 두 개
  summary,

  /// 설정 › 고급 설정: 연결 상세 · 페어링 · 해제 · 루트
  advanced,
}

class CrewDeviceSection extends ConsumerStatefulWidget {
  const CrewDeviceSection({super.key, this.mode = CrewSectionMode.summary});
  final CrewSectionMode mode;

  @override
  ConsumerState<CrewDeviceSection> createState() => _CrewDeviceSectionState();
}

class _CrewDeviceSectionState extends ConsumerState<CrewDeviceSection> {
  SettingsViewModel get vm => ref.read(settingsViewModelProvider.notifier);

  Future<void> _adbConnect() async {
    final r = await vm.connect();
    if (!mounted) return;
    if (r == ConnectOutcome.needsPairing) await _startNotificationPairing();
  }

  /// 알림 페어링: 앱이 무선 디버깅 설정을 열고, 포트를 찾으면 알림에서 코드를 받는다.
  Future<void> _startNotificationPairing() async {
    final manual = await vm.startNotificationPairing();
    if (!mounted) return;
    if (manual) await _showPairDialog();
  }

  Future<void> _showPairDialog() async {
    if (!mounted) return;
    // StatefulBuilder + 비동기 setState 는 다이얼로그 dispose 후
    // `_dependents.isEmpty` assertion 을 유발할 수 있어 전용 위젯으로 분리한다.
    final result = await showDialog<_PairResult>(
      context: context,
      builder: (ctx) => _PairDialog(discover: vm.discoverPairingPort),
    );

    if (result == null || !mounted) return;

    // 다이얼로그 라우트가 완전히 내려간 다음 프레임에 연결을 시작해
    // InheritedWidget 정리와 상태 알림이 겹치지 않게 한다.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;

    await vm.pairManual(port: result.port, code: result.code);
  }

  /// "Wi-Fi 없이도 동작"(TCP 5555)은 켜기 전에 경고하고 확인을 받는다 (M5 보안 수정, 기본값 끔)
  Future<void> _onNoWifiChanged(bool enabled) async {
    if (SettingsViewModel.needsNoWifiWarning(enabled)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => const _NoWifiWarningDialog(),
      );
      if (ok != true || !mounted) return;
    }
    await vm.setNoWifiMode(enabled);
  }

  /// 연결 해제 확인. 보안 설정 권한(WRITE_SECURE_SETTINGS)도 돌려줄지 고른다.
  Future<void> _confirmDisconnect(ControlStatus c) async {
    final r = await showDialog<_DisconnectChoice>(
      context: context,
      builder: (ctx) => _DisconnectDialog(canRevoke: c.secureSettingsGranted),
    );
    if (r == null || !mounted) return;
    await vm.disconnect(revokeSecureSettings: r.revoke);
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(settingsViewModelProvider);
    final s = ui.snapshot;
    if (s == null) return const SizedBox.shrink();
    if (widget.mode == CrewSectionMode.summary) return _summary(ui, s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _permissionSection(ui, s),
        _optionSection(ui, s),
      ],
    );
  }

  /// .state: 점 10 + 20/600 제목 · 본문 6 0 16 20 · 버튼(outline + text) · 스위치 두 줄 (margin-top 20)
  Widget _summary(SettingsUiState ui, ShipSnapshot s) {
    final d = context.doros;
    final c = ui.control;
    final String title;
    final String body;
    final Color dot;
    final String action;
    final VoidCallback? onAction;
    if (!c.supported) {
      title = '이 휴대전화는 지원하지 않아요';
      body = 'Android 11 이상에서 기기 시계를 바꿀 수 있어요. 앱과 위젯의 선박 시간은 그대로 보여요.';
      dot = d.error;
      action = '무선 디버깅 설정';
      onAction = vm.openWirelessDebugging;
    } else if (c.connected) {
      title = '준비됐어요';
      body = '휴대전화와 연결돼 있어요. 시간을 바꾸면 기기 시계도 바로 따라가요.';
      dot = d.ok;
      action = '연결 다시 설정';
      onAction = ui.canUseControl ? _adbConnect : null;
    } else if (c.needsPairing) {
      title = '한 번만 연결하면 돼요';
      body = '무선 디버깅에서 6자리 코드로 휴대전화와 연결해요.';
      dot = d.warn;
      action = '연결하기';
      onAction = ui.canUseControl ? _startNotificationPairing : null;
    } else {
      title = '연결이 끊겼어요';
      body = ui.wifiShown
          ? '같은 Wi‑Fi에서 다시 연결하면 기기 시계도 따라가요.'
          : 'Wi‑Fi에 연결되면 다시 연결할게요. 그동안 바꾼 시간은 연결되면 적용해요.';
      dot = d.warn;
      action = '다시 연결';
      onAction = ui.canUseControl ? _adbConnect : null;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        key: const ValueKey('crew-state'),
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                    color: dot, borderRadius: BorderRadius.circular(5))),
            const SizedBox(width: 10),
            Expanded(
                child: Text(title,
                    style: DorosType.title
                        .copyWith(height: 24 / 20, color: d.text))),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 0, 16),
            child: Text(
                s.pendingApply && !c.connected
                    ? '$body 바꾼 시간대는 기다렸다가 적용해요.'
                    : body,
                style: DorosType.body.copyWith(color: d.text2)),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 20),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              DorosButton(action,
                  key: const ValueKey('crew-reconnect'),
                  kind: DorosButtonKind.outline,
                  onPressed: onAction),
              DorosButton('어떻게 동작하나요?',
                  key: const ValueKey('crew-how'),
                  kind: DorosButtonKind.text,
                  onPressed: _showHowItWorks),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 20),
      DorosSwitchRow(
        key: const ValueKey('crew-auto-reconnect'),
        title: '재부팅 후 자동으로 다시 연결',
        subtitle: '같은 Wi‑Fi에서만 동작해요',
        value: c.autoReconnect,
        onChanged:
            ui.busy || !ui.hasControl ? null : (v) => vm.setAutoReconnect(v),
      ),
      DorosSwitchRow(
        key: const ValueKey('crew-no-wifi'),
        title: 'Wi‑Fi 없이도 바꾸기',
        titleSuffix: '(실험)',
        subtitle: '로밍이나 eSIM으로 바뀌어도 동작해요',
        value: c.noWifiMode,
        onChanged: ui.busy || !ui.hasControl ? null : _onNoWifiChanged,
      ),
    ]);
  }

  Future<void> _showHowItWorks() => DorosSheet.show<void>(
        context,
        builder: (ctx) => DorosSheet(
          icon: DorosIcons.info,
          title: '어떻게 동작하나요?',
          body: '휴대전화의 무선 디버깅으로 이 앱이 기기 시간대를 직접 바꿔요. '
              '처음 한 번 6자리 코드로 연결하면, 재부팅 뒤에도 같은 Wi‑Fi에서 다시 연결해요.',
          note: '연결이 없을 때 바꾼 시간은 기다렸다가 연결되면 적용해요. '
              '루트나 기기 관리자 권한은 필요 없어요.',
          primaryLabel: '확인',
          onPrimary: () => Navigator.pop(ctx),
          footnote: '자세한 연결 정보는 고급 설정에 있어요.',
        ),
      );

  Widget _permissionSection(SettingsUiState ui, ShipSnapshot s) {
    final c = ui.control;
    Widget row(String k, String v, {Color? col}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 120,
                child: Text(k, style: TextStyle(color: context.doros.text2))),
            Expanded(
                child: Text(v, style: TextStyle(color: col, height: 1.35))),
          ]),
        );

    final String adb;
    final Color adbColor;
    String? adbDetail;
    if (!c.supported) {
      adb = 'Android 11 이상 필요';
      adbColor = context.doros.error;
    } else if (c.connected) {
      adb = c.viaLoopback ? '연결됨 (Wi-Fi 없이도 동작)' : '연결됨 (무선 디버깅)';
      adbColor = context.doros.ok;
    } else if (c.needsPairing) {
      adb = '페어링 필요';
      adbColor = context.doros.warn;
    } else {
      adb = ui.wifiShown ? '미연결' : '미연결 (Wi-Fi 없음)';
      adbColor = context.doros.warn;
      adbDetail = _friendlyAdbError(c.message);
    }

    return _Group(
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: DorosSpace.margin, vertical: DorosSpace.s8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('연결 상태',
              style: DorosType.titleS.copyWith(color: context.doros.text)),
          const SizedBox(height: 8),
          row('무선 디버깅(ADB)', adb, col: adbColor),
          if (adbDetail != null) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: context.doros.surfaceDim,
                borderRadius: BorderRadius.circular(DorosRadii.code),
              ),
              child: Text(
                adbDetail,
                style: TextStyle(
                    color: context.doros.text2, fontSize: 13, height: 1.45),
              ),
            ),
          ],
          row('자동 복구', _autoRecoveryText(c),
              col: c.autoReconnect && c.secureSettingsGranted
                  ? context.doros.ok
                  : null),
          if (s.pendingApply)
            row('적용 대기', '연결되면 선박 시간대를 자동으로 적용합니다', col: context.doros.warn),
          row(
              '자동 시간대',
              switch (s.autoTimeZone) {
                1 => '켜짐 (적용 시 자동으로 끔)',
                0 => '꺼짐',
                _ => '알 수 없음'
              }),
          row('Device Owner', c.deviceOwner ? '예' : '아니오'),
          row('기기', '${s.device} · Android ${s.release} (SDK ${s.sdk})'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.tonal(
              onPressed: ui.canUseControl ? _adbConnect : null,
              child: Text(c.connected ? '다시 연결' : 'ADB 연결'),
            ),
            FilledButton.tonal(
              onPressed: ui.canUseControl ? _startNotificationPairing : null,
              child: const Text('페어링'),
            ),
            TextButton(
              onPressed: ui.canUseControl ? _showPairDialog : null,
              child: const Text('코드 직접 입력'),
            ),
            if (c.connected)
              TextButton(
                onPressed: ui.busy ? null : () => _confirmDisconnect(c),
                child: const Text('연결 해제'),
              ),
            TextButton(
                onPressed: vm.openWirelessDebugging,
                child: const Text('무선 디버깅 설정')),
          ]),
          const ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('설정 방법 (루트 불필요)'),
            childrenPadding: EdgeInsets.only(bottom: 8),
            children: [
              Text(
                '1. 설정 > 휴대전화 정보 > 소프트웨어 정보 > 빌드번호 7번 탭 → 개발자 옵션\n'
                '2. Wi-Fi 연결 상태에서 개발자 옵션 > 무선 디버깅 켜기\n'
                '   ("이 네트워크에서 항상 허용" 체크)\n'
                '3. 이 앱에서 "페어링" → 무선 디버깅 화면에서 "페어링 코드로 기기 페어링"\n'
                '4. 알림을 내려 "코드 입력"에 6자리 코드 입력 — 앱으로 돌아올 필요 없음\n'
                '5. 연결되면 ±1h·±30m / 위젯으로 시스템 시간대가 바뀝니다\n\n'
                '※ 페어링 후에는 재부팅해도 같은 Wi-Fi 에서 앱이 무선 디버깅을 자동으로 켜고 다시 연결합니다.\n'
                '※ 무선 디버깅은 Wi-Fi 에 연결돼 있어야 켜집니다. "항상 허용"은 공유기(AP)마다 따로 저장되므로, '
                '선내처럼 AP 가 여러 대면 처음 붙는 AP 에서 뜨는 확인 창에서 "항상 허용"을 한 번씩 눌러 주세요.\n'
                '※ "Wi-Fi 없이도 동작"을 켜 두면 한 번 연결된 뒤로는 Wi-Fi 가 끊기거나 로밍·eSIM 으로 바뀌어도 동작합니다. '
                '재부팅 후에는 Wi-Fi 에서 한 번 다시 연결돼야 합니다.\n'
                '※ 연결이 없을 때 바꾼 시간은 "적용 대기"로 저장했다가, 다시 연결되면 자동으로 적용합니다.\n'
                '※ 구글 계정이 있어도 동작합니다 (Device Owner/루트 불필요).\n'
                '※ 무선 디버깅이 꺼져 있어도 위젯은 "표시 전용"으로 동작합니다.\n'
                '※ 30분 단위 시간대는 UTC−9:30, +3:30, +4:30, +5:30, +6:30, +9:30만 기기 시간대까지 바뀝니다. '
                '나머지(예: UTC+1:30)는 표시만 합니다.\n'
                '※ 진단 기록은 이 기기에만 저장됩니다.',
                style: TextStyle(height: 1.5),
              ),
            ],
          ),
        ]),
      ),
    );
  }

  Widget _optionSection(SettingsUiState ui, ShipSnapshot s) {
    return _Group(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          DorosSwitchRow(
            key: const ValueKey('crew-root'),
            title: '루트(su) 사용',
            subtitle: (s.useRoot
                ? (s.rootVerified == true
                    ? '루트 권한으로도 시도합니다'
                    : '루트 확인 실패 — 루팅된 기기 전용')
                : 'ADB가 안 될 때 대체 수단 (루팅 기기 전용)'),
            value: s.useRoot,
            onChanged: ui.busy ? null : (v) => vm.setUseRoot(v),
          ),
        ]),
      ),
    );
  }
}

String _autoRecoveryText(ControlStatus c) {
  if (!c.autoReconnect) return '꺼짐';
  if (c.secureSettingsGranted) return '준비됨 — 재부팅 후 자동으로 다시 연결';
  return c.everConnected ? '권한 부여 실패 — 다시 연결해 보세요' : '첫 연결 후 자동으로 설정됩니다';
}

/// 긴 영문 소켓 에러를 상태 줄에 넣지 않고, 읽기 쉬운 한글로 요약한다.
String? _friendlyAdbError(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final e = raw.toLowerCase();
  if (e.contains('econnrefused') || e.contains('connection refused')) {
    return '연결이 거절되었습니다. 무선 디버깅이 켜져 있는지, '
        '페어링이 필요한지 확인하세요.';
  }
  if (e.contains('pair')) {
    return '페어링이 필요합니다. "페어링" 버튼으로 6자리 코드를 입력하세요.';
  }
  if (e.contains('timeout') || e.contains('timed out')) {
    return '연결 시간이 초과되었습니다. Wi-Fi와 무선 디버깅을 확인한 뒤 다시 시도하세요.';
  }
  // 원문이 너무 길면 앞부분만
  final t = raw.trim().replaceAll('\n', ' ');
  return t.length > 160 ? '${t.substring(0, 160)}…' : t;
}

/// "Wi-Fi 없이도 동작" 켜기 전 경고 (파괴적·보안 확인이라 다이얼로그)
class _NoWifiWarningDialog extends StatelessWidget {
  const _NoWifiWarningDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ADB 포트(5555)를 열까요?'),
      content: const SingleChildScrollView(
        child: Text(
          '켜면 이 휴대폰의 ADB(디버깅 연결)가 TCP 5555 포트로 열립니다.\n\n'
          '• 같은 Wi-Fi(선내 Wi-Fi·공용 Wi-Fi 포함)에 있는 다른 기기도 이 휴대폰에 ADB 접속을 시도할 수 있습니다.\n'
          '• 예전에 "항상 허용"한 PC 는 확인 창 없이 이 휴대폰의 셸 권한을 얻을 수 있습니다.\n'
          '• 처음 보는 기기의 허용 요청은 반드시 거부하세요.\n'
          '• USB 디버깅도 함께 켜져, 일부 금융 앱이 실행을 거부할 수 있습니다.\n\n'
          '5555 대기는 재부팅하면 풀리고, 이 스위치를 끄면 바로 닫습니다. '
          '꼭 필요할 때만 켜세요.',
          style: TextStyle(height: 1.45),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('위험을 알고 켜기'),
        ),
      ],
    );
  }
}

class _DisconnectChoice {
  const _DisconnectChoice({required this.revoke});
  final bool revoke;
}

/// 연결 해제 확인 + 보안 설정 권한 회수 선택
class _DisconnectDialog extends StatefulWidget {
  const _DisconnectDialog({required this.canRevoke});

  /// 앱이 WRITE_SECURE_SETTINGS 를 가지고 있음 (첫 연결 때 스스로 부여)
  final bool canRevoke;

  @override
  State<_DisconnectDialog> createState() => _DisconnectDialogState();
}

class _DisconnectDialogState extends State<_DisconnectDialog> {
  var _revoke = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('연결을 해제할까요?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '무선 디버깅(ADB) 연결을 끊습니다. 다시 연결하기 전까지 기기 시간대는 바뀌지 않고 '
            '위젯은 "표시 전용"으로 동작합니다.',
            style: TextStyle(height: 1.45),
          ),
          if (widget.canRevoke) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _revoke,
              onChanged: (v) => setState(() => _revoke = v ?? false),
              title: const Text('보안 설정 권한도 돌려주기'),
              subtitle: const Text(
                  '첫 연결 때 앱이 스스로 받은 WRITE_SECURE_SETTINGS 권한을 회수합니다 (pm revoke). '
                  '무선 디버깅 자동 켜기·자동 복구도 멈추며, 다시 쓰려면 다시 연결하면 됩니다.'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, _DisconnectChoice(revoke: _revoke)),
          child: const Text('연결 해제'),
        ),
      ],
    );
  }
}

class _PairResult {
  const _PairResult(this.port, this.code);
  final int port;
  final String code;
}

/// 페어링 입력 다이얼로그 — 컨트롤러/비동기 탐색 수명을 State 가 소유한다.
class _PairDialog extends StatefulWidget {
  const _PairDialog({required this.discover});

  /// 페어링 포트 자동 탐색 (없으면 null)
  final Future<int?> Function() discover;

  @override
  State<_PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<_PairDialog> {
  final _portCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  var _discovering = true;

  @override
  void initState() {
    super.initState();
    _discover();
  }

  Future<void> _discover() async {
    final p = await widget.discover();
    if (!mounted) return;
    setState(() {
      _discovering = false;
      if (p != null && _portCtrl.text.isEmpty) _portCtrl.text = '$p';
    });
  }

  @override
  void dispose() {
    _portCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final port = int.tryParse(_portCtrl.text.trim()) ?? 0;
    final code = _codeCtrl.text.trim();
    Navigator.pop(context, _PairResult(port, code));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('무선 디버깅 페어링'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '알림 입력을 쓸 수 없을 때의 대체 방법입니다.\n'
              '설정의 코드 창은 다른 앱으로 전환하면 닫히므로, '
              '화면 분할로 설정과 이 앱을 함께 띄운 상태에서 입력하세요.\n\n'
              '1. 개발자 옵션 > 무선 디버깅 > "페어링 코드로 기기 페어링"\n'
              '2. 포트는 자동으로 찾습니다 (안 되면 화면의 IP 주소:포트 중 포트)\n'
              '3. 6자리 코드를 입력 후 페어링',
              style: TextStyle(height: 1.45),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _portCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: '페어링 포트',
                hintText: _discovering ? '자동 탐색 중…' : '포트 번호',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _codeCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6자리 페어링 코드',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(onPressed: _submit, child: const Text('페어링')),
      ],
    );
  }
}

/// 카드 없이 묶는다 (Direction 3: 카드 대신 간격·헤어라인)
class _Group extends StatelessWidget {
  const _Group({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
