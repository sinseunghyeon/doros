import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/doros_theme.dart';
import 'doros_icon.dart';

export 'doros_icon.dart';

/// 마스코트 (아이콘 ② 고양이). 빈 화면 112–120, 적용 완료 시트 72 에만 쓴다.
class DorosMascot extends StatelessWidget {
  const DorosMascot({super.key, this.size = 112});
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: Image.asset(
          'assets/images/doros-cat.png',
          width: size,
          height: size,
          semanticLabel: '도로스 고양이',
          errorBuilder: (_, __, ___) => SizedBox(width: size, height: size),
        ),
      );
}

/// .iconbtn / .ab .ib — 48×48, 아이콘 24. 기본 색 text-2 (앱바 안은 text)
class DorosIconButton extends StatelessWidget {
  const DorosIconButton(this.icon,
      {super.key,
      required this.onPressed,
      this.tooltip,
      this.color,
      this.size = 24});
  final DorosIconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final col = onPressed == null ? c.text3 : (color ?? c.text2);
    Widget w = SizedBox(
      width: 48,
      height: 48,
      child: InkResponse(
        onTap: onPressed,
        radius: 24,
        child: Center(child: DorosIcon(icon, size: size, color: col)),
      ),
    );
    w = Semantics(
        button: true, label: tooltip, enabled: onPressed != null, child: w);
    if (tooltip != null) w = Tooltip(message: tooltip!, child: w);
    return w;
  }
}

/// 탭 최상위 화면의 큰 제목 (.bigt: 8 24 4, Headline 28/34). [trailing] 은 아이콘 버튼 자리.
class LargeTitle extends StatelessWidget {
  const LargeTitle(this.text, {super.key, this.trailing, this.padding});
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Padding(
      padding: padding ??
          EdgeInsets.fromLTRB(DorosSpace.margin, 8,
              trailing == null ? DorosSpace.margin : 12, 4),
      child: SizedBox(
        height: trailing == null ? null : 48,
        child: Row(children: [
          Expanded(
              child: Text(text,
                  style: DorosType.headline.copyWith(color: c.text))),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}

/// 하위 화면 앱바 (.ab: 높이 56, 4·8 여백, 아이콘 48 text 색, 제목 20/600)
class DorosAppBar extends StatelessWidget implements PreferredSizeWidget {
  const DorosAppBar({
    super.key,
    required this.title,
    this.leading = DorosAppBarLeading.back,
    this.actions = const [],
    this.height = 56,
    this.onLeading,
  });

  final String title;
  final DorosAppBarLeading leading;
  final List<Widget> actions;
  final double height;
  final VoidCallback? onLeading;

  /// 전체 화면 편집(.fsd): 닫기(채운 X, text-2) · 높이 64 · 오른쪽 12
  const DorosAppBar.fullscreen({
    super.key,
    required this.title,
    this.actions = const [],
    this.onLeading,
  })  : leading = DorosAppBarLeading.closeFilled,
        height = 64;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final (icon, color, tip) = switch (leading) {
      DorosAppBarLeading.back => (DorosIcons.back, c.text, '뒤로'),
      DorosAppBarLeading.backFilled => (DorosIcons.mBack, c.text2, '뒤로'),
      DorosAppBarLeading.close => (DorosIcons.close, c.text, '닫기'),
      DorosAppBarLeading.closeFilled => (DorosIcons.mClose, c.text2, '닫기'),
    };
    return Material(
      color: c.bg,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.only(
                left: 4,
                right: leading == DorosAppBarLeading.closeFilled ? 12 : 8),
            child: Row(children: [
              DorosIconButton(icon,
                  key: const ValueKey('appbar-leading'),
                  tooltip: tip,
                  color: color,
                  onPressed:
                      onLeading ?? () => Navigator.of(context).maybePop()),
              const SizedBox(width: 4),
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DorosType.title.copyWith(color: c.text)),
              ),
              ...actions,
            ]),
          ),
        ),
      ),
    );
  }
}

enum DorosAppBarLeading { back, backFilled, close, closeFilled }

/// 설정식 섹션 머리글 (.sh: 28 24 8, 13/600 accent). [muted] 면 text-2 (계정 화면).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text,
      {super.key, this.muted = false, this.padding, this.trailing});
  final String text;
  final bool muted;
  final EdgeInsetsGeometry? padding;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(24, 28, 24, 8),
      child: Row(children: [
        Expanded(
          child: Text(text,
              style: DorosType.label.copyWith(
                  color: muted ? c.text2 : c.accent,
                  fontWeight: FontWeight.w600)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// 내용 섹션 머리글 (.dsec / .sec-h: title-s 16/600 + 오른쪽 라벨)
class TitleSHeader extends StatelessWidget {
  const TitleSHeader(this.text,
      {super.key,
      this.trailing,
      this.padding = const EdgeInsets.fromLTRB(24, 20, 24, 8)});
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
              child:
                  Text(text, style: DorosType.titleS.copyWith(color: c.text))),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 글자 링크 (t-label accent, 탭 영역만 넓힌다)
class LabelLink extends StatelessWidget {
  const LabelLink(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Text(text,
            style: DorosType.label.copyWith(color: context.doros.accent)),
      );
}

/// 상태 색 (상태 줄·불일치 표시에만 쓴다)
enum StatusTone { ok, warn, error, neutral }

/// 상태 줄 (.status 14/20 500, 8px 점, 간격 8) + 선택 둘째 줄(13 text-2, 왼쪽 16)
class StatusLine extends StatelessWidget {
  const StatusLine({
    super.key,
    required this.text,
    required this.tone,
    this.detail,
    this.busy = false,
  });

  final String text;
  final StatusTone tone;
  final String? detail;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final color = switch (tone) {
      StatusTone.ok => c.ok,
      StatusTone.warn => c.warn,
      StatusTone.error => c.error,
      StatusTone.neutral => c.text2,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (busy)
          SizedBox(
              width: 8,
              height: 8,
              child:
                  CircularProgressIndicator(strokeWidth: 1.5, color: c.text2))
        else
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: tone == StatusTone.neutral ? c.text3 : color,
                shape: BoxShape.circle),
          ),
        const SizedBox(width: DorosSpace.s8),
        Expanded(
            child: Text(text,
                style: DorosType.status
                    .copyWith(color: color, fontFeatures: DorosType.tnum))),
      ]),
      if (detail != null && detail!.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 4),
          child: Text(detail!,
              style: DorosType.label.copyWith(
                  color: c.text2,
                  fontWeight: FontWeight.w400,
                  fontFeatures: DorosType.tnum)),
        ),
    ]);
  }
}

/// 버튼 종류 (.btn-filled / -tonal / -text / -outline)
enum DorosButtonKind { filled, tonal, text, outline }

/// .btn (40, 모서리 20, 14/600) · [large] = .bl (52, 모서리 26, 15/600, 가로 꽉)
class DorosButton extends StatelessWidget {
  const DorosButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = DorosButtonKind.filled,
    this.large = false,
    this.icon,
    this.trailingIcon,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final DorosButtonKind kind;
  final bool large;
  final DorosIconData? icon;
  final DorosIconData? trailingIcon;

  /// 글자색 바꾸기 (예: 취소 text-2)
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final enabled = onPressed != null;
    final (bg, fg, border) = switch (kind) {
      DorosButtonKind.filled => (
          enabled ? c.accent : c.surfaceSunk,
          enabled ? c.onAccent : c.text3,
          null
        ),
      DorosButtonKind.tonal => (
          enabled ? c.accentSoft : c.surfaceDim,
          enabled ? c.accent : c.text3,
          null
        ),
      DorosButtonKind.text => (
          Colors.transparent,
          enabled ? (color ?? c.accent) : c.text3,
          null
        ),
      DorosButtonKind.outline => (
          Colors.transparent,
          enabled ? (color ?? c.text) : c.text3,
          BorderSide(color: c.lineStrong)
        ),
    };
    final h = large ? 52.0 : 40.0;
    final pad = kind == DorosButtonKind.text && !large ? 12.0 : 20.0;
    final style =
        (large ? DorosType.buttonL : DorosType.button).copyWith(color: fg);
    final content = Row(
      mainAxisSize: large ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          DorosIcon(icon!, size: 18, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(label,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: 8),
          DorosIcon(trailingIcon!, size: 18, color: fg),
        ],
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: border ?? BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Container(
            height: h,
            width: large ? double.infinity : null,
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Center(
                widthFactor: large ? null : 1,
                child: ExcludeSemantics(child: content)),
          ),
        ),
      ),
    );
  }
}

/// .row: 최소 56, 8 24, 간격 16. 제목 body-m + 보조 caption text-3 (간격 2).
class DorosRow extends StatelessWidget {
  const DorosRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.color,
    this.minHeight = 56,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    this.titleSuffix,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// 행 전체 색 (accent 행·삭제 err 행). 보조 줄은 그대로 text-3.
  final Color? color;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  /// 제목 뒤 흐린 글자 ("(실험)")
  final String? titleSuffix;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final fg = color ?? c.text;
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: padding,
        child: Row(crossAxisAlignment: crossAxisAlignment, children: [
          if (leading != null) ...[
            IconTheme.merge(
                data: IconThemeData(color: fg, size: 24), child: leading!),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: title),
                    if (titleSuffix != null)
                      TextSpan(
                          text: ' $titleSuffix',
                          style: TextStyle(
                              color: c.text3, fontWeight: FontWeight.w400)),
                  ]),
                  style: DorosType.bodyM.copyWith(color: fg),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: DorosType.caption.copyWith(
                          color: c.text3, fontFeatures: DorosType.tnum)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 16), trailing!],
        ]),
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// 스위치 행 (.row + .sw). 행 전체를 눌러도 바뀐다.
class DorosSwitchRow extends StatelessWidget {
  const DorosSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.titleSuffix,
    this.minHeight = 56,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
  });
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? titleSuffix;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: DorosRow(
          title: title,
          titleSuffix: titleSuffix,
          subtitle: subtitle,
          minHeight: minHeight,
          padding: padding,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          trailing: DorosSwitch(value: value, onChanged: onChanged),
        ),
      );
}

/// .sw: 52×32 r16. 켜짐 = accent 트랙 + 24 손잡이(오른쪽 4) · 꺼짐 = surface-sunk + 2px line-strong 테두리 + 16 손잡이(왼쪽 6, text-3)
class DorosSwitch extends StatelessWidget {
  const DorosSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final enabled = onChanged != null;
    const d = Duration(milliseconds: 160);
    return Semantics(
      toggled: value,
      enabled: enabled,
      onTap: enabled ? () => onChanged!(!value) : null,
      child: GestureDetector(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.38,
          child: AnimatedContainer(
            duration: d,
            width: 52,
            height: 32,
            decoration: BoxDecoration(
              color: value ? c.accent : c.surfaceSunk,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: value ? Colors.transparent : c.lineStrong, width: 2),
            ),
            child: AnimatedAlign(
              duration: d,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: d,
                // 테두리 2 안쪽 기준: 켜짐 오른쪽 4-2=2, 꺼짐 왼쪽 6-2=4
                margin: EdgeInsets.only(left: value ? 0 : 4, right: value ? 2 : 0),
                width: value ? 24 : 16,
                height: value ? 24 : 16,
                decoration: BoxDecoration(
                  color: value ? c.onAccent : c.text3,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 오른쪽 셰브런 (설정 '더 보기' 행: 채운 chevron 22)
class RowChevron extends StatelessWidget {
  const RowChevron({super.key, this.size = 22});
  final double size;
  @override
  Widget build(BuildContext context) =>
      DorosIcon(DorosIcons.mChevron, size: size, color: context.doros.text2);
}

/// 빈 화면 (마스코트 + 제목 + 설명). 버튼은 화면 아래 [DorosFooter] 에 둔다.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.body,
    this.mascotSize = 112,
    this.actions = const [],
    this.bodyGap = 28,
  });

  final String title;
  final String? body;
  final double mascotSize;

  /// 설명 바로 아래 버튼 (dday-empty 처럼 가운데 묶음일 때)
  final List<Widget> actions;
  final double bodyGap;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DorosMascot(size: mascotSize),
          const SizedBox(height: DorosSpace.s20),
          Text(title,
              textAlign: TextAlign.center,
              style: DorosType.title.copyWith(color: c.text)),
          if (body != null) ...[
            const SizedBox(height: DorosSpace.s8),
            Text(body!,
                textAlign: TextAlign.center,
                style: DorosType.body.copyWith(color: c.text2)),
          ],
          if (actions.isNotEmpty) ...[
            SizedBox(height: bodyGap),
            for (final a in actions) a,
          ],
        ],
      ),
    );
  }
}

/// 화면 아래 버튼 묶음 (.foot2: 16 24 32, 간격 8). 하단 안전 영역을 더한다.
class DorosFooter extends StatelessWidget {
  const DorosFooter({super.key, required this.children, this.bottom = 32});
  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 16, 24, math.max(bottom, bottom + inset - 16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// 헤어라인 (1px line). [inset] 이면 좌우 24 (.divider)
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.inset = false});
  final bool inset;

  @override
  Widget build(BuildContext context) => Container(
        height: 1,
        margin: inset ? const EdgeInsets.symmetric(horizontal: 24) : null,
        color: context.doros.line,
      );
}

/// 상태 점 (.pdot 8): 당직 = 채운 text, 휴식 = 1.5px text-2 테두리
class PersonDot extends StatelessWidget {
  const PersonDot({super.key, required this.watch, this.size = 8});
  final bool watch;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: watch ? c.text : null,
        border: watch ? null : Border.all(color: c.text2, width: 1.5),
      ),
    );
  }
}

/// 알림 줄 (.note: 아이콘 20 text-2, 간격 12, 14/21 text-2)
class DorosNote extends StatelessWidget {
  const DorosNote({super.key, required this.icon, required this.text});
  final DorosIconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      DorosIcon(icon, size: 20, color: c.text2),
      const SizedBox(width: 12),
      Expanded(
        child: Text(text,
            style: DorosType.body.copyWith(
                fontSize: 14,
                height: 21 / 14,
                color: c.text2,
                letterSpacing: -0.07)),
      ),
    ]);
  }
}

/// 칩 (.chip: 32, 0 14, 모서리 8, 1px line-strong, 14/500 · 선택 accent-soft/accent/600)
class DorosChip extends StatelessWidget {
  const DorosChip(this.label,
      {super.key, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : null,
            borderRadius: BorderRadius.circular(8),
            border:
                Border.all(color: selected ? Colors.transparent : c.lineStrong),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(label,
                style: DorosType.button.copyWith(
                    color: selected ? c.accent : c.text,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    fontFeatures: DorosType.tnum)),
          ),
        ),
      ),
    );
  }
}

/// 세그먼트 (.seg: 40 · 1px line-strong · 모서리 20 · 14/500, 선택 accent-soft/accent/600 + 체크 18)
class DorosSegmented<T> extends StatelessWidget {
  const DorosSegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelect,
    this.keyOf,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;
  final Key Function(T)? keyOf;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Container(
      height: 40,
      decoration: BoxDecoration(
        border: Border.all(color: c.lineStrong),
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) Container(width: 1, color: c.lineStrong),
          Expanded(
            child: Semantics(
              button: true,
              selected: values[i] == selected,
              child: InkWell(
                key: keyOf?.call(values[i]),
                onTap: () => onSelect(values[i]),
                child: Container(
                  color: values[i] == selected ? c.accentSoft : null,
                  alignment: Alignment.center,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (values[i] == selected) ...[
                      DorosIcon(DorosIcons.mCheck, size: 18, color: c.accent),
                      const SizedBox(width: 6),
                    ],
                    Text(label(values[i]),
                        style: DorosType.button.copyWith(
                            color: values[i] == selected ? c.accent : c.text,
                            fontWeight: values[i] == selected
                                ? FontWeight.w600
                                : FontWeight.w500)),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// 입력 칸 테두리 (.field: 56 · 1px line-strong · 모서리 6 · 0 16 · 라벨 위 −9 왼쪽 12, 12 text-2, 배경 bg).
/// [focused] 면 2px accent + 라벨 accent.
class DorosFieldBox extends StatelessWidget {
  const DorosFieldBox({
    super.key,
    required this.label,
    required this.child,
    this.trailing,
    this.focused = false,
    this.onTap,
  });
  final String label;
  final Widget child;
  final Widget? trailing;
  final bool focused;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final box = Stack(clipBehavior: Clip.none, children: [
      Container(
        height: 56,
        padding: EdgeInsets.symmetric(horizontal: focused ? 15 : 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: focused ? c.accent : c.lineStrong, width: focused ? 2 : 1),
        ),
        child: Row(children: [
          Expanded(child: child),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      ),
      Positioned(
        left: 12,
        top: -9,
        child: Container(
          color: c.bg,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(label,
              style: DorosType.caption
                  .copyWith(color: focused ? c.accent : c.text2)),
        ),
      ),
    ]);
    if (onTap == null) return box;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
          behavior: HitTestBehavior.opaque, onTap: onTap, child: box),
    );
  }
}

/// 글자 입력 칸 (.field) — 포커스면 2px accent. [maxLength] 면 오른쪽에 "n/max" (caption text-3).
class DorosTextField extends StatefulWidget {
  const DorosTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.maxLength,
    this.onChanged,
    this.fieldKey,
  });
  final TextEditingController controller;
  final String label;
  final String? hint;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final Key? fieldKey;

  @override
  State<DorosTextField> createState() => _DorosTextFieldState();
}

class _DorosTextFieldState extends State<DorosTextField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return DorosFieldBox(
      label: widget.label,
      focused: _focus.hasFocus,
      trailing: widget.maxLength == null
          ? null
          : Text(
              '${widget.controller.text.characters.length}/${widget.maxLength}',
              style: DorosType.caption
                  .copyWith(color: c.text3, fontFeatures: DorosType.tnum)),
      child: TextField(
        key: widget.fieldKey,
        controller: widget.controller,
        focusNode: _focus,
        maxLength: widget.maxLength,
        onChanged: (v) {
          setState(() {});
          widget.onChanged?.call(v);
        },
        style: DorosType.body.copyWith(fontSize: 16, color: c.text),
        cursorColor: c.accent,
        decoration: InputDecoration(
          isCollapsed: true,
          counterText: '',
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: widget.hint,
          hintStyle: DorosType.body.copyWith(fontSize: 16, color: c.text3),
        ),
      ),
    );
  }
}
