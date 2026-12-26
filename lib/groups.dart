import 'exams.dart';

String examKey(Exam r) {
  if (r['examKey'] != null) return r['examKey'];
  if (r['sourceType'] == 'guide') return r['id'];
  final name = (r['name'] ?? '').toString();
  final title = (r['title'] ?? '').toString();
  final text = '$name $title';
  bool has(String p) => RegExp(p, caseSensitive: false).hasMatch(text);
  if (r['site'] == 'NTA' || r['category'] == 'Entrance') {
    if (has(r'\bJEE\s*\(?Main\b|Joint Entrance Examination\s*\(?Main\b'))
      return 'study:JEE Main';
    if (has(r'\bJEE\s*\(?Advanced\b')) return 'study:JEE Advanced';
    if (has(r'\bCUET\s*[\(\- ]*PG\b')) return 'study:CUET PG';
    if (has(r'\bCUET\s*[\(\- ]*UG\b')) return 'study:CUET UG';
    if (has(r'\bNEET\s*[\(\- ]*UG\b')) return 'study:NEET UG';
    if (has(r'\bNEET\s*[\(\- ]*PG\b')) return 'study:NEET PG';
    if (has(r'\bCMAT\b|Common Management Admission Test')) return 'study:CMAT';
    if (has(r'\bNIFTEE\b|National Institute of Fashion Technology Entrance') &&
        !has(r'Ph\.?D|NLEA|M\.?Des only'))
      return 'study:NIFT Entrance Exam · BDes and BFTech';
    if (has(r'\bWBJEE\b')) return 'study:WBJEE';
    if (has(r'\bJEECUP\b') && !has('post diploma|lateral entry'))
      return 'study:JEECUP · Group A';
    if (has(r'\bNCHM(?:CT)?\s*JEE\b')) return 'study:NCHMCT JEE';
    if (has(r'\bIIT JAM\b')) return 'study:IIT JAM';
  }
  if (r['site'] == 'BPSC') {
    final ad = RegExp(
      r'Advt\.?\s*No\.?\s*[:.-]?\s*0*(\d+)\s*/\s*(20\d\d)',
      caseSensitive: false,
    ).firstMatch(title);
    if (ad != null) return 'BPSC:bpsc-${ad[1]}-${ad[2]}';
  }
  if (r['site'] == 'BPSC' &&
      has('Exploration.*Excavation Officer') &&
      has('27/2026'))
    return 'BPSC:bpsc-27-2026';
  final id = (r['id'] ?? '').toString();
  if (id.isNotEmpty && !id.startsWith('http')) return "${r['site']}:$id";
  if (has(r'\b(?:RRB|Railway)\b') && !has('IBPS')) {
    final cen = RegExp(
      r'\bCEN\s*(?:No\.?)?\s*(\d{1,2})/(\d{4})',
      caseSensitive: false,
    ).firstMatch(text);
    if (cen != null) return 'rail:${cen[1]}/${cen[2]}';
  }
  if (r['site'] == 'IBPS' || has(r'\bIBPS\b')) {
    final crp = RegExp(
      r'\bCRP[-_ ](CSA|PO|SPL|RRB)(?:/MTs?)?[-_ ]([XIV]+)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (crp != null) return 'ibps:${crp[1]}-${crp[2]}'.toUpperCase();
  }
  return r['url'];
}

String noticeCode(Exam n) => "${n['url']}|${n['title']}".toLowerCase();
List<Exam> noticesOf(Exam r) => List<Exam>.from(r['notices'] ?? []);
String normalTitle(Exam n) => n['title'].toString().toLowerCase().replaceAll(
  RegExp(r'[^a-z0-9\u0900-\u097f]'),
  '',
);
List<Exam> uniqueNotices(Iterable<Exam> list) {
  final titles = <String>{}, links = <String>{}, seen = <String>{};
  final out = <Exam>[];
  for (final n in list) {
    if (!seen.add(noticeCode(n))) continue;
    final title = normalTitle(n);
    final link = n['url'] ?? '';
    if ((title.length >= 12 && titles.contains(title)) ||
        (link.isNotEmpty &&
            links.contains(link) &&
            link.toLowerCase().contains('.pdf')))
      continue;
    titles.add(title);
    links.add(link);
    out.add(n);
  }
  return out;
}

List<Exam> groupCards(Iterable<Exam> rows, Map results) {
  final groups = <String, List<Exam>>{};
  for (final i in rows) {
    groups.putIfAbsent(examKey(i), () => []).add(i);
  }
  final cards = <Exam>[];
  for (final entry in groups.entries) {
    final members = entry.value;
    final guides = members.where((r) => r['sourceType'] == 'guide');
    final primary = guides.isNotEmpty
        ? guides.first
        : members.firstWhere(
            (r) => r['close'] != null,
            orElse: () => members.firstWhere(
              (r) => !publisher(r),
              orElse: () => members.first,
            ),
          );
    final card = <String, dynamic>{...primary, 'examKey': entry.key};
    if (entry.key.startsWith('rail:'))
      card['name'] = 'Railway RRB • CEN ${entry.key.substring(5)}';
    if (entry.key.startsWith('IBPS:'))
      card['name'] = 'IBPS • CRP ${entry.key.substring(5)}';
    final notes = <Exam>[];
    for (final member in members) {
      if (member['sourceType'] == 'guide') continue;
      if (!publisher(member)) {
        notes.add({
          for (final k in ['url', 'title', 'stage', 'seen', 'status'])
            if (member[k] != null) k: member[k],
        });
        if (member['close'] != null || member['deadline'] != null) {
          for (final k in [
            'stage',
            'status',
            'opens',
            'close',
            'deadline',
            'pay',
            'apply',
            'exam',
            'eligibility',
            'detail',
          ]) {
            if (member[k] != null) card[k] = member[k];
          }
        }
        if (member['level'] != null &&
            guides.isEmpty &&
            (card['level'] ?? 0) == 0)
          card['level'] = member['level'];
        if (member['resultDate'] != null || results[member['id']] != null)
          card['resultDate'] = member['resultDate'] ?? results[member['id']];
      } else {
        for (final link in member['officialLinks'] ?? []) {
          if (link['kind'] == 'Document')
            notes.add({
              'title': member['title'],
              'stage': 'Document',
              'url': link['url'],
              'seen': member['seen'],
              'unverified': true,
            });
        }
      }
    }
    notes.addAll(noticesOf(primary));
    card['notices'] = uniqueNotices(notes);
    cards.add(card);
  }
  return cards;
}

List<String> revision(Exam i) => [
  for (final n in noticesOf(i)) noticeCode(n),
  for (final k in [
    'opens',
    'close',
    'deadline',
    'pay',
    'exam',
    'examDate',
    'admitDate',
    'resultDate',
  ])
    if (i[k] != null) '$k=${i[k]}',
];
bool hasUpdates(Exam i) =>
    i['readVersion'] is List &&
    revision(i).any((v) => !(i['readVersion'] as List).contains(v));

void refreshSaved(Map<String, Exam> saved, List<Exam> feed, DateTime today) {
  final cards = {for (final row in feed) examKey(row): row};
  for (final key in saved.keys.toList()) {
    final old = saved[key]!;
    final next = cards[key];
    if (next == null) {
      old['status'] = 'Stale';
      continue;
    }
    final past = noticesOf(old)
        .where((n) {
          final seen = DateTime.tryParse(n['seen'] ?? '');
          if (seen == null || today.difference(seen).inDays > 60) return false;
          if (n['stage'] == 'Result' &&
              old['resultDate'] != null &&
              next['resultDate'] == null)
            return false;
          return true;
        })
        .map((n) => <String, dynamic>{...n, 'cached': true});
    saved[key] = {
      ...next,
      'notices': uniqueNotices([...noticesOf(next), ...past]),
      'readVersion': old['readVersion'] ?? revision(old),
    };
  }
}
