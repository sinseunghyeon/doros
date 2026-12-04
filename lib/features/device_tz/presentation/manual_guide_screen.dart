import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../domain/manual_guide.dart';
import 'city_table_screen.dart';

/// 기기 시간대 직접 변경 안내 (store·iOS, 목업 `ios-manual-guide` / `android-manual-guide`).
class ManualGuideScreen extends ConsumerWidget {
  const ManualGuideScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
      builder: (_) => const ManualGuideScreen(),
      settings: const RouteSettings(name: '/device-tz/guide'));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final caps = ref.watch(capabilitiesProvider);
    final offset =
        ref.watch(shipStateProvider.select((s) => s.snapshot?.offsetMinutes)) ??
            ref.read(settingsRepositoryProvider).shipOffset();
    final g = buildManualGuide(offset, isIos: caps.platform == 'ios');
    final city = g.city;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: const DorosAppBar(title: '기기 시간대 맞추기'),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(city == null ? '선박 시간' : '이 도시를 고르세요',
                          style: DorosType.label.copyWith(color: c.text2)),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(city?.nameKo ?? g.offsetText,
                              key: const ValueKey('tz-guide-city'),
                              style: DorosType.headline.copyWith(
                                  color: c.text,
                                  fontSize: 40,
                                  height: 46 / 40,
                                  letterSpacing: -1.2)),
                          if (city != null) ...[
                            const SizedBox(width: 10),
                            Text(g.offsetText,
                                style: DorosType.body.copyWith(
                                    color: c.accent,
                                    fontFeatures: DorosType.tnum)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(g.cityCaption,
                          style: DorosType.caption.copyWith(
                              color: city == null ? c.warn : c.text3)),
                    ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Hairline(),
                      for (var i = 0; i < g.steps.length; i++)
                        _Step(n: i + 1, step: g.steps[i]),
                      for (final n in g.notes) ...[
                        const SizedBox(height: 24),
                        DorosNote(icon: DorosIcons.info, text: n),
                      ],
                      SizedBox(height: g.notes.isEmpty ? 24 : 14),
                      const DorosNote(
                          icon: DorosIcons.refresh,
                          text: '도로스로 돌아오면 맞게 바뀌었는지 자동으로 확인할게요.'),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: DorosButton('시간대별 추천 도시 전체 보기',
                            kind: DorosButtonKind.text,
                            onPressed: () => Navigator.of(context)
                                .push(CityTableScreen.route())),
                      ),
                    ]),
              ),
            ],
          ),
        ),
        DorosFooter(children: [
          if (city != null && g.buttonLabel.isNotEmpty)
            DorosButton(g.buttonLabel,
                key: const ValueKey('guide-open-settings'),
                large: true,
                onPressed: () =>
                    ref.read(devicePlatformProvider).openDateSettings()),
          if (g.footnote.isNotEmpty)
            Text(g.footnote,
                textAlign: TextAlign.center,
                style: DorosType.caption.copyWith(color: c.text3)),
        ]),
      ]),
    );
  }
}

/// .li-row: 번호 16 (body-m text-3) · 간격 16 · 위아래 14 · 아래 헤어라인
class _Step extends StatelessWidget {
  const _Step({required this.n, required this.step});
  final int n;
  final GuideStep step;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 16,
          child: Text('$n',
              style: DorosType.bodyM
                  .copyWith(color: c.text3, fontFeatures: DorosType.tnum)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(step.title, style: DorosType.bodyM.copyWith(color: c.text)),
            if (step.sub != null)
              Text(step.sub!,
                  style: DorosType.caption.copyWith(color: c.text3)),
          ]),
        ),
      ]),
    );
  }
}

/// 공통 시트 7 (`sheet-7-device-tz`): 기기 시계도 맞출까요? → 바꾸는 방법 보기 / 앱에서만 볼게요
Future<void> showDeviceTzSheet(BuildContext context, WidgetRef ref) async {
  final s = ref.read(shipStateProvider).snapshot;
  if (s == null) return;
  final city = dstFreeCityFor(s.offsetMinutes);
  final nowUtc = DateTime.fromMillisecondsSinceEpoch(ref.read(nowMsProvider)(),
      isUtc: true);
  final dev =
      fmtTime(nowUtc.add(Duration(minutes: s.systemOffsetMinutes)), sec: false);
  final name = city?.nameKo ?? s.label;
  final go = await DorosSheet.show<bool>(
    context,
    builder: (ctx) => DorosSheet(
      icon: DorosIcons.tz,
      title: '기기 시계도 ',
      titleValue: s.label,
      titleSuffix: '${_josa(s.label, withRo)} 맞출까요?',
      body: '지금 기기는 ${offsetLabel(s.systemOffsetMinutes)} · ${withIeyo(dev)}. '
          '설정에서 시간대를 ‘$name’${_josa(name, withRo)} 바꾸면 알람과 캘린더도 선박 시간을 따라요.',
      note: '도로스는 기기 시간대를 직접 바꿀 수 없어요. 바꾸는 곳까지 안내해 드려요.',
      primaryLabel: '바꾸는 방법 보기',
      onPrimary: () => Navigator.pop(ctx, true),
      secondaryLabel: '앱에서만 볼게요',
      onSecondary: () => Navigator.pop(ctx, false),
    ),
  );
  if (go == true && context.mounted) {
    await Navigator.of(context).push(ManualGuideScreen.route());
  }
}

/// 조사만 떼어 낸다 ("서울" → "로")
String _josa(String word, String Function(String) f) =>
    f(word).substring(word.length);
