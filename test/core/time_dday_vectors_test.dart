import 'dart:convert';
import 'dart:io';

import 'package:doros/core/time/dday.dart';
import 'package:doros/core/time/zones.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = File('test/fixtures/time_dday_vectors.json').readAsStringSync();
  final vectors = jsonDecode(raw) as Map<String, dynamic>;

  group('Zones shared vectors', () {
    test('clampOffset', () {
      for (final row in vectors['zones_clamp'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          clampOffset(m['input'] as int),
          m['expected'] as int,
          reason: 'input=${m['input']}',
        );
      }
    });

    test('offsetLabel', () {
      for (final row in vectors['zones_label'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          offsetLabel(m['input'] as int),
          m['expected'] as String,
          reason: 'input=${m['input']}',
        );
      }
    });

    test('systemZoneId', () {
      for (final row in vectors['zones_zoneId'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          systemZoneId(m['input'] as int),
          m['expected'] as String?,
          reason: 'input=${m['input']}',
        );
      }
    });

    test('displayZoneId', () {
      for (final row in vectors['zones_displayZoneId'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          displayZoneId(m['input'] as int),
          m['expected'] as String,
          reason: 'input=${m['input']}',
        );
      }
    });
  });

  group('Dday shared vectors', () {
    test('daysLeft', () {
      for (final row in vectors['dday_daysLeft'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          daysLeft(
            m['date'] as String,
            m['offsetMin'] as int,
            nowMs: m['nowMs'] as int,
          ),
          m['expected'] as int?,
          reason: 'row=$m',
        );
      }
    });

    test('ddayLabel', () {
      for (final row in vectors['dday_label'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          ddayLabel(m['days'] as int),
          m['expected'] as String,
          reason: 'days=${m['days']}',
        );
      }
    });

    test('nextMidnightMs', () {
      for (final row in vectors['dday_nextMidnightMs'] as List<dynamic>) {
        final m = row as Map<String, dynamic>;
        expect(
          nextMidnightMs(
            m['offsetMin'] as int,
            nowMs: m['nowMs'] as int,
          ),
          m['expected'] as int,
          reason: 'row=$m',
        );
      }
    });
  });
}
