import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/doros_theme.dart';
import 'doros_widgets.dart';

/// 시트 아이콘 자리의 상태 (스펙 Round 3 「안내 시트 컴포넌트」)
enum DorosSheetTone { normal, error }

/// 공통 안내 바텀시트 (iOS·Android 같은 모양, build3 `.bs`). 다이얼로그는 파괴적 확인에만 쓴다.
///
/// 슬롯(위→아래): 손잡이 32×4 → 아이콘 32 (로딩 32 · 마스코트 72) → 제목 20/26 → 본문 15/22
/// → 보조 문구(위 헤어라인, 아이콘 18 + 13/19) → [child] → 주 버튼 52 → 보조 버튼 48 → 각주 12/16.
/// 간격: 12 24 32(iOS 42) · 손잡이→아이콘 20 · →제목 16 · →본문 8 · →보조 16(+위 12) · →버튼 24 · 버튼 사이 8 · →각주 4.
class DorosSheet extends StatelessWidget {
  const DorosSheet({
    super.key,
    required this.title,
    this.titleValue,
    this.titleSuffix,
    this.titleValueAccent = false,
    this.icon,
    this.mascot = false,
    this.loading = false,
    this.tone = DorosSheetTone.normal,
    this.body,
    this.note,
    this.noteWarn = false,
    this.child,
    this.primaryLabel,
    this.onPrimary,
    this.primaryBusy = false,
    this.secondaryLabel,
    this.onSecondary,
    this.secondaryOutlined = false,
    this.footnote,
  });

  /// 제목. [titleValue] 가 있으면 그 부분(예: "UTC+9")만 고정폭 숫자로 [title] 뒤에 붙인다.
  final String title;
  final String? titleValue;

  /// [titleValue] 뒤에 붙는 글자 ("기기 시계도 " + "UTC+9" + "로 맞출까요?")
  final String? titleSuffix;

  /// [titleValue] 를 강조색으로 (build3 `.ttl b` — 위치 추천 "UTC+9")
  final bool titleValueAccent;
  final DorosIconData? icon;

  /// 적용 완료에만 (마스코트 72)
  final bool mascot;

  /// 시트 전체 로딩 (아이콘 자리에 진행 원, 주 버튼 없음)
  final bool loading;
  final DorosSheetTone tone;
  final String? body;
  final String? note;
  final bool noteWarn;

  /// 목록·입력 같은 사용자 내용 (본문 아래)
  final Widget? child;
  final String? primaryLabel;
  final VoidCallback? onPrimary;

  /// 짧은 처리: 주 버튼 안에 진행 원 + "적용 중"
  final bool primaryBusy;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool secondaryOutlined;
  final String? footnote;

  /// 시트를 띄운다. 결과는 `Navigator.pop(context, value)` 로 돌려준다.
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool scrollControlled = true,
  }) =>
      showModalBottomSheet<T>(
        context: context,
        useSafeArea: true,
        useRootNavigator: true,
        showDragHandle: false,
        isScrollControlled: scrollControlled,
        builder: builder,
      );

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final iconColor = tone == DorosSheetTone.error ? c.error : c.accent;
    final viewInset = MediaQuery.viewInsetsOf(context).bottom;
    final safe = MediaQuery.paddingOf(context).bottom;
    Widget? lead;
    if (loading) {
      lead = SizedBox(
        width: 32,
        height: 32,
        child: CircularProgressIndicator(
            strokeWidth: 3, color: c.accent, backgroundColor: c.surfaceSunk),
      );
    } else if (mascot) {
      // .ic.m: 높이 72, 이미지 72 를 왼쪽에 · 위로 4 (DorosMascot 의 Center 가 가운데로 끌지 않게 폭 고정)
      lead = Transform.translate(
        offset: const Offset(0, -4),
        child:
            const SizedBox(width: 72, height: 72, child: DorosMascot(size: 72)),
      );
    } else if (icon != null) {
      lead = DorosIcon(icon!, size: 32, color: iconColor);
    }
    final children = <Widget>[
      Center(
        child: Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
              color: c.lineStrong, borderRadius: BorderRadius.circular(2)),
        ),
      ),
      const SizedBox(height: 20),
      if (lead != null) ...[
        Align(alignment: Alignment.centerLeft, child: lead),
        const SizedBox(height: DorosSpace.s16),
      ],
      Text.rich(
        TextSpan(children: [
          TextSpan(text: title),
          if (titleValue != null)
            TextSpan(
                text: titleValue,
                style: TextStyle(
                    fontFeatures: DorosType.tnum,
                    color: titleValueAccent ? c.accent : null)),
          if (titleSuffix != null) TextSpan(text: titleSuffix),
        ]),
        style: DorosType.title.copyWith(color: c.text),
      ),
      if (body != null) ...[
        const SizedBox(height: DorosSpace.s8),
        Text(body!,
            style: DorosType.body
                .copyWith(color: c.text2, fontFeatures: DorosType.tnum)),
      ],
      if (note != null) ...[
        const SizedBox(height: DorosSpace.s16),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 0.5),
              child: DorosIcon(noteWarn ? DorosIcons.warn : DorosIcons.info,
                  size: 18, color: noteWarn ? c.warn : c.text2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(note!,
                  style: DorosType.label.copyWith(
                      height: 19 / 13,
                      fontWeight: FontWeight.w400,
                      color: c.text2,
                      fontFeatures: DorosType.tnum)),
            ),
          ]),
        ),
      ],
      if (child != null) ...[
        const SizedBox(height: DorosSpace.s16),
        child!,
      ],
      if (primaryLabel != null && !loading) ...[
        const SizedBox(height: DorosSpace.s24),
        primaryBusy
            ? _BusyButton(color: c)
            : DorosButton(primaryLabel!,
                key: const ValueKey('sheet-primary'),
                large: true,
                onPressed: onPrimary),
      ],
      if (secondaryLabel != null) ...[
        SizedBox(
            height: primaryLabel != null && !loading
                ? DorosSpace.s8
                : DorosSpace.s24),
        if (secondaryOutlined || loading)
          DorosButton(secondaryLabel!,
              key: const ValueKey('sheet-secondary'),
              large: true,
              kind: DorosButtonKind.outline,
              onPressed: onSecondary)
        else
          SizedBox(
            height: 48,
            child: DorosButton(secondaryLabel!,
                key: const ValueKey('sheet-secondary'),
                large: true,
                kind: DorosButtonKind.text,
                onPressed: onSecondary),
          ),
      ],
      if (footnote != null) ...[
        const SizedBox(height: DorosSpace.s4),
        Text(footnote!,
            textAlign: TextAlign.center,
            style: DorosType.caption.copyWith(color: c.text3)),
      ],
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(DorosSpace.margin, 12, DorosSpace.margin,
          math.max(32.0, safe + 8) + viewInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _BusyButton extends StatelessWidget {
  const _BusyButton({required this.color});
  final DorosColors color;

  @override
  Widget build(BuildContext context) => Container(
        height: 52,
        decoration: BoxDecoration(
            color: color.surfaceSunk, borderRadius: BorderRadius.circular(26)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: color.text2)),
          const SizedBox(width: DorosSpace.s8),
          Text('적용 중', style: DorosType.buttonL.copyWith(color: color.text2)),
        ]),
      );
}
