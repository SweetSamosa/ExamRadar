typedef Exam = Map<String, dynamic>;

const tracks = ['Jobs', 'College entrance', 'Other'];
String examTrack(Exam i) {
  if (i['sourceType'] == 'guide' && i['category'] == 'Entrance')
    return 'College entrance';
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
              'www.admissions.nid.edu',
              'www.natboard.edu.in',
              'webmail.natboard.edu.in',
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
    add(
      i['url'],
      i['sourceType'] == 'guide' ? 'Official exam portal' : 'Official notice',
    );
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

const fieldsOfStudy = [
  'Engineering',
  'Medicine',
  'Nursing',
  'Science',
  'Commerce',
  'Arts & humanities',
  'Management',
  'Law',
  'Design',
  'Architecture',
  'Pharmacy',
  'Agriculture',
  'Hospitality',
  'Computer applications',
  'Education',
  'Polytechnic',
];
String recordKey(Exam i) => i['sourceType'] == 'guide' ? i['id'] : i['url'];

List<String> fieldsFor(Exam i) {
  if (i['fields'] is List) return List<String>.from(i['fields']);
  final text = "${i['name']} ${i['title']}";
  bool has(String pattern) =>
      RegExp(pattern, caseSensitive: false).hasMatch(text);
  if (has(r'\b(CUET|Common University Entrance Test)\b'))
    return [
      'Arts & humanities',
      'Commerce',
      'Science',
      'Management',
      if (has(r'\bPG\b')) 'Computer applications' else 'Agriculture',
    ];
  if (has(
    r'\b(JEE Main|Joint Entrance Examination|JEE Advanced|KIITEE|BARC)\b',
  ))
    return ['Engineering', if (has(r'B.?Arch|Paper 2')) 'Architecture'];
  if (has(r'\b(CMAT|CAT|MBA|MAT|XAT|IPMAT)\b')) return ['Management'];
  if (has(r'\b(NEET|UGMAC|PGMAC|MBBS|BDS|AIIMS)\b')) return ['Medicine'];
  if (has(r'\b(NIFT|NIFTEE|NID|UCEED|CEED)\b')) return ['Design'];
  if (has(r'\b(WBJEE|MHT CET|GUJCET|KCET)\b'))
    return has('pharmacy') ? ['Pharmacy'] : ['Engineering', 'Pharmacy'];
  if (has(r'\b(CLAt|AILET|LLB|LLM)\b')) return ['Law'];
  if (has(r'JEECUP|polytechnic')) return ['Polytechnic'];
  if (has(r'DELED|D\.El\.Ed|B\.Ed')) return ['Education'];
  return [];
}

bool eligibleAudience(
  Exam i,
  String role,
  int level,
  Set<String> interests, {
  bool unknown = false,
}) {
  final studying = role == 'Student';
  final track = examTrack(i);
  if (studying ? track != 'College entrance' : track != 'Jobs') return false;
  final text = "${i['name']} ${i['title']}";
  bool has(String pattern) =>
      RegExp(pattern, caseSensitive: false).hasMatch(text);
  if (has(
        r'\b(recruitment|vacanc(?:y|ies)|teaching posts?|job|invigilators|empanelment|apprentice|assistant professor|staff selection|engagement of)\b',
      ) &&
      studying)
    return false;
  if (!studying &&
      (i['category'] == 'Entrance' &&
          !has(r'recruitment|invigilator|empanelment|engagement|vacanc')))
    return false;
  if (level < 3 &&
      has(
        r'\b(PG(?:MAC|DM|DAC)?|post[\s-]*grad\w*|masters?|M[. ]?(?:Tech|Des|Arch|BA|CA|Sc|Ed|Phil|Com|Pharm)|LL[. ]?M|CAT|CMAT|XAT|GATE|CEED|JAM|Ph[. ]?D|doctoral|graduate(?:s)?|graduation)\b',
      ))
    return false;
  if (level < 4 && has(r'\b(Ph[. ]?D|doctoral|engineering postgraduates)\b'))
    return false;
  var min = i['level'] as int? ?? 0;
  if (level == 5 &&
      (studying || min == 4 || has(r'\b(post[ -]?graduate|masters?|PG)\b'))) {
    return min == 5 &&
        (!studying ||
            interests.isEmpty ||
            fieldsFor(i).any(interests.contains));
  }
  if (!studying) return min > 0 ? level >= min : unknown;
  final fields = fieldsFor(i);
  if (fields.isEmpty ||
      (interests.isNotEmpty && !fields.any(interests.contains)))
    return false;
  if (i['sourceType'] != 'guide') {
    if (has(
      r'\b(CMAT|CUET[\s(-]*PG|PGMAC|NEET[\s-]*PG|MBA|MCA|GATE|CAT|CEED|JAM|BARC)\b',
    ))
      min = 3;
    else if (has(r'\bJEECUP\b'))
      min = 1;
    else if (has(
      r'\b(JEE Main|Joint Entrance Examination|NIFTEE|NIFT|UGMAC|WBJEE|NEET[\s-]*UG|CUET[\s(-]*UG|DELED)\b',
    ))
      min = 2;
  }
  // Higher qualifications do not imply interest in a lower admission tier.
  return min > 0 && min == level;
}

bool selectedRegion(Exam i, String scope, String region) {
  final state = i['state'];
  if (state == 'Central') return scope != 'State';
  return scope != 'Central' &&
      state != null &&
      state != 'Other' &&
      (region == 'All states' || region == state);
}
