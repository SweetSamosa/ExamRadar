import '../lib/status.dart';

void main() {
  final row = <String, dynamic>{
    'stage': 'Applications',
    'opens': '2026-12-01',
    'close': '2026-12-31',
  };
  void check(String when, String expected, {bool fresh = true}) {
    final result = windowStatus(row, DateTime.parse(when), fresh: fresh);
    if (result != expected)
      throw StateError('$when got $result expected $expected');
  }

  check('2026-11-30T18:29Z', 'Upcoming');
  check('2026-11-30T18:30Z', 'LIVE');
  check('2026-12-30T18:30Z', 'Check closing time');
  check('2026-12-31T18:30Z', 'Closed');
  row['deadline'] = '2026-12-31T17:00:00+05:30';
  check('2026-12-31T11:29Z', 'LIVE');
  check('2026-12-31T11:30Z', 'Closed');
  check('2026-12-30T00:00Z', 'Check updates', fresh: false);
  row['opensAt'] = '2026-12-01T12:00:00+05:30';
  check('2026-12-01T06:29Z', 'Upcoming');
  check('2026-12-01T06:30Z', 'LIVE');
  row['status'] = 'Review required';
  check('2026-12-30T00:00Z', 'Under review');
  row['resultDate'] = '2026-12-24';
  check('2026-12-30T00:00Z', 'Result declared');
  print('11 status checks passed');
}
