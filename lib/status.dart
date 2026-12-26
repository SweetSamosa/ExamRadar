// Centralize application status so Saved, Search and Exams use the same rule.
String windowStatus(
  Map<String, dynamic> row,
  DateTime instant, {
  required bool fresh,
}) {
  if (row['resultDate'] != null) return 'Result declared';
  if (row['status'] == 'Review required') return 'Under review';
  if (row['stage'] != 'Applications') return row['stage'] ?? 'Notice';
  if (!fresh || row['status'] == 'Stale') return 'Check updates';
  final open = DateTime.tryParse(
    row['opensAt'] ?? "${row['opens']}T00:00:00+05:30",
  );
  final end = DateTime.tryParse("${row['close']}T00:00:00+05:30");
  if (open == null || end == null || end.isBefore(open)) return 'Check dates';
  if (instant.isBefore(open)) return 'Upcoming';
  if (row['deadline'] != null) {
    final cutoff = DateTime.tryParse(row['deadline']);
    if (cutoff == null || cutoff.isBefore(open)) return 'Check dates';
    return instant.isBefore(cutoff) ? 'LIVE' : 'Closed';
  }
  if (!instant.isBefore(end.add(const Duration(days: 1)))) return 'Closed';
  if (!instant.isBefore(end)) return 'Check closing time';
  return 'LIVE';
}
