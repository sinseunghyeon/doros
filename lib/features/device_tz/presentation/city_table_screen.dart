import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/time/dst_free_cities.dart';
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_widgets.dart';

/// 시간대별 DST 없는 대표 도시 표 (설정 › 시간대별 추천 도시). store·iOS 사용자가 설정 앱에서 고를 도시.
class CityTableScreen extends ConsumerWidget {
  const CityTableScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
      builder: (_) => const CityTableScreen(),
      settings: const RouteSettings(name: '/settings/cities'));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.doros;
    final current =
        ref.watch(shipStateProvider.select((s) => s.snapshot?.offsetMinutes));
    final offsets = allSupportedOffsets();
    return Scaffold(
      backgroundColor: c.bg,
      appBar: const DorosAppBar(title: '시간대별 추천 도시'),
      body: ListView.builder(
        itemCount: offsets.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(DorosSpace.margin,
                  DorosSpace.s8, DorosSpace.margin, DorosSpace.s16),
              child: Text(
                '일광 절약 시간(서머타임)이 없는 도시만 골랐어요. 휴대전화 설정 › 날짜 및 시간에서 '
                '이 도시를 고르면 1년 내내 같은 선박 시간을 유지해요.',
                style: DorosType.body.copyWith(color: c.text2),
              ),
            );
          }
          final o = offsets[i - 1];
          final city = dstFreeCityFor(o);
          final selected = o == current;
          final pickable = city != null && city.pickableInSettings;
          return Container(
            key: ValueKey('city-$o'),
            color: selected ? c.accentSoft : null,
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(
                horizontal: DorosSpace.margin, vertical: DorosSpace.s12),
            child: Row(children: [
              SizedBox(
                width: 96,
                child: Text(offsetLabel(o),
                    style: DorosType.zone
                        .copyWith(color: selected ? c.accent : c.text)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pickable
                          ? '${city.nameKo} · ${city.nameEn}'
                          : (city != null ? city.nameKo : '도시 없음'),
                      style: DorosType.bodyM
                          .copyWith(color: pickable ? c.text : c.text2),
                    ),
                    Text(
                      pickable
                          ? [
                              city.countryKo,
                              if (city.alsoKo.isNotEmpty)
                                '같은 시각: ${city.alsoKo.join(', ')}',
                            ].join(' · ')
                          : '설정에서 고를 수 없어요 · 앱과 위젯에만 표시돼요',
                      style: DorosType.caption
                          .copyWith(color: pickable ? c.text3 : c.warn),
                    ),
                  ],
                ),
              ),
              if (selected)
                DorosIcon(DorosIcons.check, size: 22, color: c.accent),
            ]),
          );
        },
      ),
    );
  }
}
