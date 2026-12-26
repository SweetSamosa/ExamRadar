typedef Exam = Map<String, dynamic>;

const tracks = ['Jobs', 'College entrance', 'Other'];
String examTrack(Exam i) {
  final text = "${i['name']} ${i['title']}";
  bool has(String p) => RegExp(p, caseSensitive: false).hasMatch(text);
  if (has(
    r'\b(recruitment|vacanc(y|ies)|engagement of|empanelment|non.teaching|assistant professor|appointment of|invigilators)\b',
  ))
    return 'Jobs';
  if (has(
    r'\b(AISSEE|SHRESHTA|Sainik School|School Admission|SHRI School|Awasiya School|SWAYAM|Army Cadet College|Study Webs|My NTA Profile|Rashtriya Military Schools?)\b',
  ))
    return 'Other';
  if (has(
    r'\b(CUET|JEE Main|Joint Entrance Examination|CMAT|NIFTEE|KIITEE|PGMAC|UGMAC|JEECUP|NEET|B.Ed admissions?)\b',
  ))
    return 'College entrance';
  if (i['category'] == 'Entrance') {
    if (i['site'] == 'NTA' && !has(r'admission|entrance|NIFT')) return 'Other';
    return 'College entrance';
  }
  return 'Jobs';
}

bool profileMatch(
  Exam i,
  int level,
  String scope,
  String region, {
  bool unknown = false,
}) {
  final state = i['state'];
  if (state == 'Central'
      ? scope == 'State'
      : scope == 'Central' ||
            state == null ||
            state == 'Other' ||
            (region != 'All states' && region != state))
    return false;
  final minimum = i['level'] as int? ?? 0;
  return minimum > 0 ? level >= minimum : unknown;
}

bool publisher(Exam i) => i['sourceType'] == 'publisher';
Map<String, String> officialLinks(Exam i, Set<String> hosts) {
  final links = <String, String>{};
  void add(dynamic raw, String kind) {
    if (raw is! String || raw.contains(RegExp(r'[\\\r\n]'))) return;
    final u = Uri.tryParse(raw);
    if (u == null ||
        u.scheme != 'https' ||
        u.userInfo.isNotEmpty ||
        u.hasPort ||
        !(hosts.contains(u.host) ||
            const {
              'www.ibps.in',
              'ibpsreg.ibps.in',
              'ibps.in',
              'www.pspcl.in',
              'uiic.co.in',
            }.contains(u.host) ||
            RegExp(r'\.(gov|nic|ac|res)\.in$').hasMatch(u.host)))
      return;
    if (RegExp(
      r'redirect|https?[:%]',
      caseSensitive: false,
    ).hasMatch(u.path + u.query + u.fragment))
      return;
    links.putIfAbsent(
      raw,
      () => u.path.toLowerCase().endsWith('.pdf') ? 'Official PDF' : kind,
    );
  }

  if (!publisher(i)) {
    add(i['url'], 'Official notice');
    add(i['apply'], 'Application portal');
  }
  for (final l in i['officialLinks'] ?? []) {
    add(
      l['url'],
      l['kind'] == 'Application portal'
          ? 'Application portal'
          : l['kind'] == 'Document'
          ? 'Official document'
          : 'Official site',
    );
  }
  for (final url in i['sources'] ?? []) {
    add(url, 'Official site');
  }
  return links;
}

const stages = ['Registration', 'Exam date', 'Admit card', 'Result'];
List<String?> milestones(Exam i, DateTime ist) {
  final values = List<String?>.filled(4, null);
  if (publisher(i) || ['Review required', 'Stale'].contains(i['status']))
    return values;
  final title = (i['title'] ?? '').toString();
  bool has(String p) => RegExp(p, caseSensitive: false).hasMatch(title);
  final open = DateTime.tryParse("${i['opens']}T00:00:00Z");
  if (open != null && !ist.isBefore(open)) values[0] = i['opens'];
  if (i['examDate'] != null ||
      i['exam'] != null ||
      has(
        r'(?:announcement|declaration|regarding|notification) of (?:the )?(?:exam(?:ination)? dates?|schedule)|exam(?:ination)? schedule (?:announced|released)',
      )) {
    if (!has(r'postpon|cancel|tentative|withdraw'))
      values[1] = i['examDate'] ?? i['exam'] ?? 'Date announced';
  }
  if (i['admitDate'] != null ||
      has(
        r'(release|issuance|display|issue) of (?:the )?admit cards?|admit cards? (?:released|issued|available)',
      )) {
    if (!has(r'will be|postpon|cancel|withdraw|to be released'))
      values[2] = i['admitDate'] ?? 'Released';
  }
  if (i['resultDate'] != null) values[3] = i['resultDate'];
  return values;
}
