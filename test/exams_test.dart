import '../lib/exams.dart';

void main() {
  void check(bool ok) {
    if (!ok) throw StateError('Exam check failed');
  }

  final job = <String, dynamic>{
    'name': 'BPSC',
    'state': 'Bihar',
    'level': 3,
    'category': 'Jobs',
    'title': 'Recruitment',
    'url': 'https://bpsc.bihar.gov.in/notice.pdf',
    'secondary': 'https://example.com/',
  };
  check(profileMatch(job, 3, 'State', 'Bihar'));
  check(!profileMatch(job, 2, 'Both', 'Bihar'));
  check(!profileMatch(job, 4, 'State', 'Goa'));
  check(!profileMatch(job, 4, 'Central', 'Bihar'));
  check(profileMatch(job, 5, 'Both', 'All states'));
  final college = {
    ...job,
    'state': 'Central',
    'name': 'JEE Main',
    'title': 'Joint Entrance Examination',
    'category': 'Entrance',
  };
  check(examTrack(college) == 'College entrance');
  check(!profileMatch(college, 3, 'State', 'All states'));
  check(profileMatch(college, 3, 'Both', 'Bihar'));
  check(examTrack({...college, 'title': 'Recruitment notification'}) == 'Jobs');
  check(!profileMatch({...job, 'level': 0}, 3, 'State', 'Bihar'));
  check(profileMatch({...job, 'level': 0}, 3, 'State', 'Bihar', unknown: true));
  check(officialLinks(job, {}).length == 1);
  final report = {
    ...job,
    'sourceType': 'publisher',
    'url': 'https://example.org',
    'sources': ['https://ssc.gov.in/', 'https://ssc.gov.in.example.org/'],
    'officialLinks': [
      {'kind': 'Document', 'url': 'https://ssc.gov.in/ad.pdf'},
    ],
  };
  check(officialLinks(report, {}).length == 2);
  final today = DateTime.utc(2026, 12, 25);
  check(
    milestones({
      ...report,
      'opens': '2026-12-01',
    }, today).every((v) => v == null),
  );
  check(milestones({...job, 'opens': '2027-01-01'}, today)[0] == null);
  check(
    milestones({
      ...job,
      'title': 'Release of admit cards',
      'opens': '2026-12-01',
      'examDate': '2026-12-30',
      'resultDate': '2026-12-25',
    }, today).every((v) => v != null),
  );
  final ug = {...college, 'name': 'NEET UG', 'title': 'NEET UG', 'level': 2};
  final pg = {...ug, 'name': 'NEET PG', 'title': 'NEET PG', 'level': 3};
  check(eligibleAudience(ug, 'Student', 2, {'Medicine'}));
  check(!eligibleAudience(pg, 'Student', 2, {}));
  check(
    !eligibleAudience({...pg, 'level': 0}, 'Student', 2, {}, unknown: true),
  );
  check(!eligibleAudience({...pg, 'level': 2}, 'Student', 2, {}));
  check(!eligibleAudience(ug, 'Student', 2, {'Law'}));
  check(!eligibleAudience(ug, 'Job seeker', 2, {}));
  check(!eligibleAudience(job, 'Student', 3, {}));
  check(eligibleAudience(pg, 'Student', 3, {'Medicine'}));
  check(!eligibleAudience(pg, 'Student', 5, {}));
  check(!eligibleAudience({...job,'level':4},'Job seeker',5,{}));
  check(!eligibleAudience(ug, 'Student', 3, {}));
  check(!selectedRegion(job, 'Central', 'Bihar'));
  check(selectedRegion(job, 'Both', 'Bihar'));
  check(
    eligibleAudience(
      {
        'name': 'NCHMCT JEE',
        'site': 'NTA',
        'level': 2,
        'category': 'Entrance',
        'sourceType': 'guide',
        'fields': ['Hospitality'],
      },
      'Student',
      2,
      {'Hospitality'},
    ),
  );
  print('Exam checks passed');
}
