import 'package:flutter/material.dart';

import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';

/// sheet-6: 알림 권한을 묻기 전 설명 시트. 「계속」이면 true.
///
/// Phase 2 에선 화면만 있다 — 알림 기능·플러그인이 아직 없어 어느 흐름에도 연결하지 않았다.
Future<bool> showNotificationPermissionSheet(BuildContext context) async =>
    await DorosSheet.show<bool>(context,
        builder: (_) => const NotificationPermissionSheet()) ??
    false;

class NotificationPermissionSheet extends StatelessWidget {
  const NotificationPermissionSheet({super.key});

  @override
  Widget build(BuildContext context) => DorosSheet(
        icon: DorosIcons.bell,
        title: '알림을 켤까요?',
        body: '연결한 사람의 상태가 바뀌거나, 입출항·하선 하루 전에 알려 드려요. 종류별로 나중에 끌 수 있어요.',
        primaryLabel: '계속',
        onPrimary: () => Navigator.pop(context, true),
        secondaryLabel: '나중에',
        onSecondary: () => Navigator.pop(context, false),
        footnote: '다음에 휴대전화의 알림 권한 창이 떠요',
      );
}
