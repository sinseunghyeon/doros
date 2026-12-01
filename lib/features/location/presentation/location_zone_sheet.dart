import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../application/location_zone_flow.dart';

/// 시간대 고르기의 「현재 위치로 추천받기」 → sheet-1…5 (한 시트 안에서 단계만 바뀐다).
///
/// 추천만 하고 자동으로 바꾸지 않는다. 「UTC+9 적용」을 누르면 선박 시간을 바꾸고
/// 그 오프셋(분)을 돌려준다. 닫거나 취소하면 null.
Future<int?> showLocationZoneFlow(BuildContext context, WidgetRef ref,
    {required int current}) async {
  final flow = LocationZoneFlow(
    source: ref.read(locationSourceProvider),
    currentOffset: current,
    apply: (o) => ref.read(shipStateProvider.notifier).setOffset(o),
  );
  await flow.start();
  if (!context.mounted) {
    flow.dispose();
    return null;
  }
  // flow 는 시트가 닫히는 애니메이션까지 끝나고 시트 State 가 dispose 할 때 버린다
  final r = await DorosSheet.show<int>(context,
      builder: (_) => LocationZoneSheet(flow: flow));
  flow.cancel(); // 바깥을 눌러 닫아도 진행 중인 측정 결과는 버린다
  return r;
}

/// "UTC+9를" / "UTC+8을"
String _withEul(String w) => '$w${hasBatchim(w) ? '을' : '를'}';

class LocationZoneSheet extends StatefulWidget {
  const LocationZoneSheet({super.key, required this.flow});
  final LocationZoneFlow flow;

  @override
  State<LocationZoneSheet> createState() => _LocationZoneSheetState();
}

class _LocationZoneSheetState extends State<LocationZoneSheet>
    with WidgetsBindingObserver {
  LocationZoneFlow get flow => widget.flow;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    flow.dispose(); // 경도도 여기서 메모리에서 지운다
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 설정 앱에서 권한·위치 서비스를 켜고 돌아오면 바로 측정을 이어 간다
    if (state == AppLifecycleState.resumed) flow.recheck();
  }

  void _close([int? result]) => Navigator.of(context).pop(result);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: flow,
        builder: (context, _) => AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: KeyedSubtree(
              key: ValueKey('loc-${flow.stage.name}'), child: _stage()),
        ),
      );

  Widget _stage() {
    switch (flow.stage) {
      case LocationStage.intro:
        return DorosSheet(
          icon: DorosIcons.gps,
          title: '위치로 시간대 추천',
          body: '현재 경도를 보고 해상 시간대를 추천해 드려요. 위치는 폰에서만 쓰고 저장하거나 보내지 않아요.',
          primaryLabel: '계속',
          onPrimary: flow.continueFromIntro,
          secondaryLabel: '직접 고를게요',
          onSecondary: _close,
          footnote: '다음에 휴대전화의 위치 권한 창이 떠요',
        );
      case LocationStage.serviceOff:
        // 목업 없음 — sheet-5 와 같은 꼴
        return DorosSheet(
          icon: DorosIcons.gpsoff,
          title: '위치 서비스가 꺼져 있어요',
          body: '휴대전화 설정에서 위치를 켜 주세요. 시간대를 직접 고르는 건 위치 없이도 돼요.',
          primaryLabel: '위치 설정 열기',
          onPrimary: flow.openSettings,
          secondaryLabel: '직접 고를게요',
          onSecondary: _close,
        );
      case LocationStage.searching:
        return DorosSheet(
          loading: true,
          title: 'GPS 신호를 찾는 중',
          body: '바다에서는 수십 초~몇 분 걸릴 수 있어요.',
          // 위성 개수는 geolocator 가 주지 않아 경과 시간만 보여 준다
          note: flow.elapsedText,
          secondaryLabel: '취소',
          secondaryOutlined: true,
          onSecondary: () {
            flow.cancel();
            _close();
          },
        );
      case LocationStage.failed:
        return DorosSheet(
          icon: DorosIcons.gpsoff,
          tone: DorosSheetTone.error,
          title: '위치를 찾지 못했어요',
          body: '선체 안에서는 신호가 약해요. 창가나 갑판에서 다시 시도해 주세요.',
          primaryLabel: '다시 시도',
          onPrimary: flow.retry,
          secondaryLabel: '시간대 직접 고르기',
          onSecondary: _close,
        );
      case LocationStage.recommend:
        final rec = flow.recommendedOffset!;
        final label = offsetLabel(rec);
        final same = flow.sameAsCurrent;
        final eul = _withEul(label).substring(label.length);
        return DorosSheet(
          icon: DorosIcons.gps,
          title: '현재 위치 기준 ',
          titleValue: label,
          titleValueAccent: true,
          titleSuffix: '$eul 추천해요',
          body: flow.recommendBody,
          note: '항구·영해 근처에선 현지 시간을 쓰고, 선박 시간은 선장이 정해요.',
          noteWarn: true,
          primaryLabel: same ? '확인' : '$label 적용',
          primaryBusy: flow.applying,
          onPrimary: same
              ? _close
              : () async {
                  final o = await flow.applyRecommendation();
                  if (mounted && o != null) _close(o);
                },
          secondaryLabel: same ? null : '닫기',
          onSecondary: flow.applying ? null : _close,
        );
      case LocationStage.denied:
        return DorosSheet(
          icon: DorosIcons.pinoff,
          title: '위치 권한이 꺼져 있어요',
          body:
              '추천을 받으려면 설정에서 도로스의 위치를 ‘앱을 사용하는 동안’으로 허용해 주세요. 시간대를 직접 고르는 건 권한 없이도 돼요.',
          primaryLabel: '설정 열기',
          onPrimary: flow.openSettings,
          secondaryLabel: '직접 고를게요',
          onSecondary: _close,
        );
    }
  }
}
