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
  print('Exam checks passed');
}
