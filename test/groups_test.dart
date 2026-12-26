import '../lib/groups.dart';
import '../lib/exams.dart';

import 'dart:convert';
import 'dart:io';

void main() {
  void check(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  final guide = <String, dynamic>{
    'id': 'study:CUET PG',
    'site': 'NTA',
    'name': 'CUET PG',
    'url': 'https://exams.nta.nic.in/cuet-pg/',
    'sourceType': 'guide',
    'title': 'CUET PG',
    'category': 'Entrance',
    'level': 3,
  };
  final app = <String, dynamic>{
    'id': 'CUET PG 2027',
    'name': 'CUET PG 2027',
    'site': 'NTA',
    'url': 'https://nta.ac.in/cuet.pdf',
    'title': 'Application CUET (PG) 2027',
    'stage': 'Applications',
    'close': '2027-01-11',
    'opens': '2026-12-21',
    'seen': '2026-12-26',
  };
  final correction = <String, dynamic>{
    ...app,
    'title': 'CUET PG correction',
    'url': 'https://nta.ac.in/correct.pdf',
    'stage': 'Correction',
  }..remove('close');
  final rows = groupCards([guide, app, correction, correction], {});
  check(
    rows.length == 1 && noticesOf(rows.first).length == 2,
    'One card and two notices',
  );
  check(rows.first['close'] == '2027-01-11', 'Deadline retained');
  final saved = <String, Exam>{examKey(app): app};
  final today = DateTime.utc(2026, 12, 26);
  refreshSaved(saved, rows, today);
  check(saved.values.first['id'] == guide['id'], 'Legacy bookmark migrated');
  saved.values.first['readVersion'] = revision(rows.first);
  check(!hasUpdates(saved.values.first), 'Marked read');
  final update = <String, dynamic>{
    ...correction,
    'url': 'https://nta.ac.in/exam.pdf',
    'title': 'CUET PG exam schedule announced',
    'stage': 'Schedule',
  };
  refreshSaved(saved, groupCards([guide, app, update], {}), today);
  check(hasUpdates(saved.values.first), 'New notice detected');
  check(
    noticesOf(saved.values.first).length == 3,
    'Retain previous correction',
  );
  saved.values.first['readVersion'] = revision(saved.values.first);
  refreshSaved(
    saved,
    groupCards([guide, app, update], {'CUET PG 2027': '2026-12-26'}),
    today,
  );
  check(hasUpdates(saved.values.first), 'Result detected');
  check(
    examKey({...guide, 'id': 'study:CUET UG'}) != examKey(guide),
    'UG and PG separate',
  );
  final file = File.fromUri(Platform.script.resolve('../web/feed.json'));
  final feed = jsonDecode(file.readAsStringSync());
  final cards = groupCards(List<Exam>.from(feed['items']), feed['results']);
  final guides = cards.where((i) => i['sourceType'] == 'guide').toList();
  print(
    'Guides ${guides.length} • notices ${guides.fold<int>(0, (n, i) => n + noticesOf(i).length)}',
  );
  for (final g in guides) {
    if (noticesOf(g).isEmpty) print("Missing: ${g['name']}");
  }
  print(
    'Student records outside guide list: ${cards.where((i) => i['sourceType'] != 'guide' && [1, 2, 3, 4].any((level) => eligibleAudience(i, 'Student', level, {}))).map((i) => i['name']).toList()}',
  );
  print('Grouping and refresh tests passed');
}
