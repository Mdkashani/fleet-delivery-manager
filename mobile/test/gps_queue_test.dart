import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import '../lib/cloudflare_api.dart';

void main() {
  test('GPS queue keeps only points belonging to the active shift', () {
    final oldPoint = jsonEncode({'shift_id': 'old-shift', 'lat': 35.0});
    final currentPoint = jsonEncode({'shift_id': 'new-shift', 'lat': 36.0});
    final invalid = '{not-json';

    expect(
      filterGpsQueueForShift([oldPoint, currentPoint, invalid], 'new-shift'),
      [currentPoint],
    );
  });

  test('GPS queue is empty when no point belongs to the active shift', () {
    final point = jsonEncode({'shift_id': 'old-shift'});
    expect(filterGpsQueueForShift([point], 'new-shift'), isEmpty);
  });

  test('D1 integer approval flags count as approved earnings', () {
    expect(isApprovedEarning(1), isTrue);
    expect(isApprovedEarning(true), isTrue);
    expect(isApprovedEarning('1'), isTrue);
    expect(isApprovedEarning(0), isFalse);
    expect(isApprovedEarning(false), isFalse);
    expect(isApprovedEarning(null), isFalse);
  });
}


    expect(isApprovedEarning(1), isTrue);
    expect(isApprovedEarning(true), isTrue);
    expect(isApprovedEarning('1'), isTrue);
    expect(isApprovedEarning(0), isFalse);
    expect(isApprovedEarning(false), isFalse);
    expect(isApprovedEarning(null), isFalse);
  });
