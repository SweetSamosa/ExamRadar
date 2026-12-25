// Web platform adapter for browser storage and calendar downloads.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'status.dart';

import 'dart:convert';
import 'dart:html' as html;

import 'package:flutter/material.dart';

const ink = Color(0xff123b36),
    accent = Color(0xff086f5d),
    mint = Color(0xffdcf4e8),
    bg = Color(0xfff4f6f3);
typedef RowData = Map<String, dynamic>;
void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ExamRadar',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: accent),
      scaffoldBackgroundColor: bg,
      useMaterial3: true,
    ),
    home: const Board(),
  ),
);
String nice(DateTime t) =>
    '${t.day} ${"Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(" ")[t.month - 1]} ${t.year}';

class Board extends StatefulWidget {
  const Board({super.key});
  @override
  State<Board> createState() => _Board();
}

class _Board extends State<Board> {
  RowData? data;
  String q = '', tab = 'All', message = '';
  bool busy = false;
  late final Timer timer, clock;
  List<RowData> directory = [];
  String filterState = 'All regions', kind = 'All types', term = '';
  bool directoryError = false;
  String area = 'All regions', track = 'All categories';
  int limit = 24;
  bool online = false;
  static const cloud =
      'https://firestore.googleapis.com/v1/projects/examradar-686ed/databases/(default)/documents/public/';
  Future<String> readShared(String key) async {
    final cache = html.window.localStorage;
    final version = cache['cloudVersion.' + key];
    final existing = cache['cloud.' + key];
    Future<RowData> getFields(String query) async {
      final raw = await html.HttpRequest.getString(cloud + key + query)
          .timeout(const Duration(seconds: 8));
      return jsonDecode(raw)['fields'];
    }

    if (version != null && existing != null) {
      final fields = await getFields('?mask.fieldPaths=version');
      if (fields['version']['stringValue'] == version) return existing;
    }
    final fields = await getFields('');
    final String raw = fields['payload']['stringValue'];
    final obj = jsonDecode(raw);
    final List rows = key == 'boards' ? obj : obj['items'];
    if (rows.isEmpty ||
        rows.any((r) => Uri.tryParse(r['url'] ?? '')?.scheme != 'https'))
      throw const FormatException('Invalid source data');
    try {
      cache['cloud.' + key] = raw;
      cache['cloudVersion.' + key] = fields['version']['stringValue'];
    } catch (_) {}
    return raw;
  }

  Future<String> boardsPayload() async {
    try {
      return await readShared('boards');
    } catch (_) {
      return html.window.localStorage['cloud.boards'] ??
          await html.HttpRequest.getString('boards.json');
    }
  }

  Future<void> loadBoards() async {
    try {
      final data = await boardsPayload().timeout(const Duration(seconds: 15));
      if (mounted)
        setState(() {
          directory = List<RowData>.from(jsonDecode(data));
          directoryError = false;
        });
    } catch (_) {
      if (mounted) setState(() => directoryError = true);
    }
  }

  bool boardMatch(RowData row, String q) => [
    row['name'],
    row['state'],
    row['tags'],
    row['kind'],
    row['url'],
  ].join(' ').toLowerCase().contains(q);
  Widget selectFilter(
    String current,
    List<String> options,
    ValueChanged<String> update,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: current,
      isExpanded: true,
      decoration: const InputDecoration(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        for (final v in options)
          DropdownMenuItem(
            value: v,
            child: Text(v, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => update(v!)),
    );
  }

  Widget boardTile(RowData b) {
    final site = Uri.parse(b['url']).host;
    final icon = switch (b['kind']) {
      'School' => Icons.menu_book_outlined,
      'Railways' => Icons.train_outlined,
      'Entrance' => Icons.school_outlined,
      'Public service' => Icons.account_balance_outlined,
      _ => Icons.work_outline,
    };
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => html.window.open(b['url'], '_blank', 'noopener'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      b['state'],
                      style: const TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.open_in_new, size: 18, color: accent),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                b['name'],
                style: const TextStyle(
                  color: ink,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  height: 1.22,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                b['kind'],
                style: const TextStyle(fontSize: 13, color: accent),
              ),
              Text(
                site,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.black54, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  final saved = <String, RowData>{};
  final search = TextEditingController();
  @override
  void initState() {
    super.initState();
    try {
      final cache = html.window.localStorage;
      if (cache['profile2'] != null) {
        final p = jsonDecode(cache['profile2']!);
        role = p[0];
        level = p[1];
        scope = p[2];
        region = p[3];
        ready = true;
      }
      if (cache['feed'] != null) data = jsonDecode(cache['feed']!);
      for (final i in jsonDecode(cache['saved'] ?? '[]')) {
        saved[i['url']] = i;
      }
    } catch (_) {
      message = 'Browser storage is unavailable.';
    }
    load();
    loadBoards();
    clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    timer = Timer.periodic(const Duration(minutes: 15), (_) => load());
  }

  @override
  void dispose() {
    timer.cancel();
    clock.cancel();
    search.dispose();
    super.dispose();
  }

  void persist() {
    try {
      html.window.localStorage['saved'] = jsonEncode(saved.values.toList());
    } catch (_) {
      message = 'Saved for this session only.';
    }
  }

  Future<void> load() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      String raw;
      try {
        raw = await readShared('notices');
        online = true;
      } catch (_) {
        online = false;
        raw =
            html.window.localStorage['cloud.notices'] ??
            await html.HttpRequest.getString('feed.json')
                .timeout(const Duration(seconds: 8));
      }
      final RowData d = jsonDecode(raw);
      if (!mounted) return;
      for (final i in d['items']) {
        if (saved.containsKey(i['url'])) saved[i['url']] = i;
      }
      for (final i in saved.values) {
        if (!d['items'].any((r) => r['url'] == i['url'])) i['status'] = 'Stale';
      }
      data = d;
      saved.removeWhere((k, i) => expired(i));
      message = online ? '' : 'Offline copy • Firebase unavailable';
      try {
        html.window.localStorage['feed'] = raw;
        persist();
      } catch (_) {
        message = 'Browser storage unavailable.';
      }
    } catch (_) {
      message = 'Refresh failed. Check your connection and try again.';
    }
    if (mounted) setState(() => busy = false);
  }

  DateTime get now => DateTime.now().toUtc().add(const Duration(minutes: 330));
  bool get stale =>
      data == null ||
      DateTime.now().difference(DateTime.parse(data!['checked'])).inHours >=
          12 ||
      message.startsWith('Refresh');
  String status(RowData i) => windowStatus(i, DateTime.now(), fresh: !stale);
  bool active(RowData i) => status(i) == 'LIVE';
  void toggle(RowData i) => setState(() {
    if (saved.containsKey(i['url'])) {
      saved.remove(i['url']);
    } else {
      saved[i['url']] = i;
    }
    persist();
  });
  void remind(RowData i, DateTime time) {
    String stamp(DateTime t) =>
        t
            .toUtc()
            .toIso8601String()
            .split('.')
            .first
            .replaceAll(RegExp('[-:]'), '') +
        'Z';
    final event = [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//ExamRadar//India//EN',
      'BEGIN:VEVENT',
      'UID:${stamp(time)}-${i['url'].hashCode}@examradar',
      'DTSTAMP:${stamp(DateTime.now())}',
      'DTSTART:${stamp(time)}',
      'DTEND:${stamp(time.add(const Duration(minutes: 15)))}',
      'SUMMARY:Check ${i['site']} notice - ${i['stage']}',
      'DESCRIPTION:Review the official notice before applying.',
      'URL:${i['url']}',
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:Check exam notice',
      'TRIGGER:PT0M',
      'END:VALARM',
      'END:VEVENT',
      'END:VCALENDAR',
      '',
    ].join('\r\n');
    final url = html.Url.createObjectUrlFromBlob(
      html.Blob([utf8.encode(event)], 'text/calendar;charset=utf-8'),
    );
    html.AnchorElement(href: url)
      ..download = 'ExamRadar-${i['site']}.ics'
      ..click();
    Timer(const Duration(seconds: 10), () => html.Url.revokeObjectUrl(url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Import the .ics file into your calendar and check its alert settings.',
        ),
      ),
    );
  }

  Future<void> details(RowData i) async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        scrollable: true,
        title: Text(
          '${i['site']}  /  ${i['stage']}',
          style: const TextStyle(color: accent, fontSize: 17),
        ),
        content: SizedBox(
          width: 490,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                i['title'],
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.3,
                  fontWeight: FontWeight.bold,
                  color: ink,
                ),
              ),
              const SizedBox(height: 16),
              if (i['stage'] == 'Applications')
                Text(
                  active(i) ? 'LIVE  •  Applications open' : status(i),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: accent,
                  ),
                ),
              Text(i['status'] ?? 'Official listing • Dates not reviewed'),
              if (i['reportedClose'] != null)
                Text(
                  "Reported deadline • ${nice(DateTime.parse(i['reportedClose']))}",
                ),
              if (i['close'] != null) ...[
                const SizedBox(height: 12),
                Text(
                  "Applications  ${i['opens']} – ${i['close']}\nPayment deadline  ${i['pay'] ?? 'See official notice'}\nExam  ${i['exam'] ?? 'Check the official schedule'}",
                  style: const TextStyle(
                    height: 1.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (i['deadline'] == null)
                  Text(i['detail'], style: const TextStyle(height: 1.5)),
                const SizedBox(height: 10),
                Text(i['eligibility'] ?? ''),
                if (i['apply'] != null)
                  TextButton(
                    onPressed: () =>
                        html.window.open(i['apply'], '_blank', 'noopener'),
                    child: const Text('Official application portal ↗'),
                  ),
              ],
              if (i['secondary'] != null)
                TextButton(
                  onPressed: () =>
                      html.window.open(i['secondary'], '_blank', 'noopener'),
                  child: const Text('Compare on Sarkari Result ↗'),
                ),
              if (i['deadline'] != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Regular deadline · ${nice(DateTime.parse(i['deadline']).add(const Duration(minutes: 330)))} · ${DateTime.parse(i['deadline']).toUtc().add(const Duration(minutes: 330)).toIso8601String().substring(11, 16)} IST',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(i['detail'], style: const TextStyle(height: 1.5)),
              ],
              const Divider(height: 32),
              const Text(
                'Calendar reminder',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text(
                'Import the downloaded event. Later date changes require a new import.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (active(i) && i['deadline'] != null)
                    for (final n in [7, 1])
                      if (DateTime.parse(i['deadline'])
                          .subtract(Duration(days: n))
                          .isAfter(DateTime.now()))
                        ActionChip(
                          label: Text(
                            n == 1 ? '1 day before' : '7 days before',
                          ),
                          onPressed: () => remind(
                            i,
                            DateTime.parse(i['deadline'])
                                .subtract(Duration(days: n)),
                          ),
                        ),
                  ActionChip(
                    label: const Text('Choose date'),
                    onPressed: () async {
                      final day = await showDatePicker(
                        context: c,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(
                          const Duration(days: 1095),
                        ),
                      );
                      if (day == null || !c.mounted) return;
                      final time = await showTimePicker(
                        context: c,
                        initialTime: const TimeOfDay(hour: 9, minute: 0),
                      );
                      if (time == null || !mounted) return;
                      final dt = DateTime(
                        day.year,
                        day.month,
                        day.day,
                        time.hour,
                        time.minute,
                      );
                      if (dt.isAfter(DateTime.now())) {
                        remind(i, dt);
                      } else if (c.mounted) {
                        showDialog<void>(
                          context: c,
                          builder: (ctx) => AlertDialog(
                            content: const Text('Choose a future time.'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('OK'),
                              ),
                            ],
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
              for (final url in i['sources'] ?? [])
                if (url != i['url'])
                  TextButton(
                    onPressed: () =>
                        html.window.open(url, '_blank', 'noopener'),
                    child: const Text('Supporting source'),
                  ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () => html.window.open(i['url'], '_blank', 'noopener'),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(
              i['sourceType'] == 'publisher'
                  ? 'Publisher listing'
                  : 'Official notice',
            ),
          ),
        ],
      ),
    );
  }

  final searchKey = GlobalKey();
  int page = 1, step = 0, level = -1;
  String role = '', scope = '', region = '', mode = 'All';
  bool ready = false;
  final levels = [
    'Below Class 10',
    'Class 10',
    'Class 12',
    'Graduate',
    'Postgraduate',
    'Doctorate',
  ];
  final regions = 'All states|Andaman and Nicobar Islands|Andhra Pradesh|Arunachal Pradesh|Assam|Bihar|Chandigarh|Chhattisgarh|Dadra and Nagar Haveli and Daman and Diu|Delhi|Goa|Gujarat|Haryana|Himachal Pradesh|Jammu and Kashmir|Jharkhand|Karnataka|Kerala|Ladakh|Lakshadweep|Madhya Pradesh|Maharashtra|Manipur|Meghalaya|Mizoram|Nagaland|Odisha|Puducherry|Punjab|Rajasthan|Sikkim|Tamil Nadu|Telangana|Tripura|Uttar Pradesh|Uttarakhand|West Bengal'
      .split('|');
  void finish() {
    try {
      html.window.localStorage['profile2'] = jsonEncode([
        role,
        level,
        scope,
        region,
      ]);
    } catch (_) {
      message = 'Preferences saved for this session only.';
    }
    setState(() {
      ready = true;
      page = 1;
      mode = 'All';
    });
  }

  bool matches(RowData i) =>
      (role == 'Student'
          ? i['category'] == 'Entrance'
          : i['category'] == 'Jobs') &&
      level >= (i['level'] ?? 0) &&
      (i['state'] == 'Central'
          ? scope != 'State'
          : scope != 'Central' &&
                (region == 'All states' || region == i['state']));
  bool expired(RowData i) {
    final result = data?['results']?[i['id']] ?? i['resultDate'];
    return result != null &&
        !now.isBefore(
          DateTime.parse(result + 'T00:00:00Z').add(const Duration(days: 15)),
        );
  }

  Widget brand() => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircleAvatar(
        backgroundColor: ink,
        child: Icon(Icons.radar, color: Color(0xffc7f890)),
      ),
      SizedBox(width: 10),
      Text(
        'ExamRadar',
        style: TextStyle(
          color: ink,
          fontSize: 23,
          fontWeight: FontWeight.w900,
          letterSpacing: -.7,
        ),
      ),
    ],
  );
  Widget heading(String s) => Text(
    s,
    style: const TextStyle(
      color: ink,
      fontSize: 29,
      height: 1.2,
      fontWeight: FontWeight.w800,
      letterSpacing: -.8,
    ),
  );
  Widget choice(
    String s,
    IconData icon,
    bool selected,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: selected ? mint : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? accent : const Color(0xffdfe6e0)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        onTap: onTap,
        leading: Icon(icon, color: accent),
        title: Text(
          s,
          style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
        ),
        trailing: Icon(
          selected ? Icons.check_circle : Icons.radio_button_unchecked,
          color: selected ? accent : Colors.black26,
        ),
      ),
    ),
  );
  Widget setup() {
    final ok = step == 0
        ? role != ''
        : step == 1
        ? level >= 0
        : scope != '' && (scope == 'Central' || region != '');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 495),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  brand(),
                  const Spacer(),
                  if (ready)
                    IconButton(
                      onPressed: () => setState(() => page = 1),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  for (int k = 0; k < 3; k++)
                    Expanded(
                      child: Container(
                        height: 5,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          color: k <= step ? accent : Colors.black12,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'STEP ${step + 1} OF 3',
                style: const TextStyle(
                  letterSpacing: 1.5,
                  color: accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              heading(
                [
                  'Which describes you?',
                  'Your highest qualification',
                  'Where are you looking?',
                ][step],
              ),
              const SizedBox(height: 7),
              Text(
                [
                  'Choose your focus. You can change it anytime.',
                  'Select the highest level you have completed.',
                  'Choose central exams, state exams or both.',
                ][step],
              ),
              const SizedBox(height: 24),
              if (step == 0)
                for (final s in ['Student', 'Job seeker'])
                  choice(
                    s,
                    s == 'Student' ? Icons.school_outlined : Icons.work_outline,
                    role == s,
                    () => setState(() => role = s),
                  ),
              if (step == 1)
                for (int k = 0; k < levels.length; k++)
                  choice(
                    levels[k],
                    Icons.book_outlined,
                    level == k,
                    () => setState(() => level = k),
                  ),
              if (step == 2) ...[
                for (final s in ['Central', 'State', 'Both'])
                  choice(
                    s,
                    s == 'Central'
                        ? Icons.account_balance_outlined
                        : s == 'State'
                        ? Icons.map_outlined
                        : Icons.layers_outlined,
                    scope == s,
                    () => setState(() => scope = s),
                  ),
                if (scope == 'State' || scope == 'Both')
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: region == '' ? null : region,
                    decoration: const InputDecoration(
                      labelText: 'State or union territory',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final s in regions)
                        DropdownMenuItem(
                          value: s,
                          child: Text(s, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => region = v!),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'All shows nationwide listings. For you uses your preferences. Live shows confirmed application windows.',
                  style: TextStyle(color: Colors.black54),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  if (step > 0)
                    IconButton(
                      onPressed: () => setState(() => step--),
                      icon: const Icon(Icons.arrow_back),
                    ),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ink,
                        minimumSize: const Size(0, 54),
                      ),
                      onPressed: !ok
                          ? null
                          : step == 2
                          ? finish
                          : () => setState(() => step++),
                      child: Text(step == 2 ? 'Show my exams' : 'Continue'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'Preferences stay in this browser.',
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget tile(RowData i) {
    final open = active(i);
    final savedHere = saved.containsKey(i['url']);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => details(i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (['NTA', 'BPSC'].contains(i['site']))
                    Flexible(
                      child: Image.network(
                        "${i['site'].toLowerCase()}.png",
                        width: i['site'] == 'NTA' ? 120 : 45,
                        height: 44,
                        fit: BoxFit.contain,
                        alignment: Alignment.centerLeft,
                        errorBuilder: (_, a, b) => Text(i['site']),
                      ),
                    )
                  else
                    Expanded(
                      child: Text(
                        i['site'],
                        style: const TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  if (['NTA', 'BPSC'].contains(i['site']))
                    const SizedBox(width: 8),
                  if (open)
                    Tooltip(
                      message: 'Applications are open',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xff067445),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 7, color: Colors.white),
                            SizedBox(width: 5),
                            Text(
                              'LIVE',
                              style: TextStyle(
                                color: Colors.white,
                                letterSpacing: 1,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: savedHere ? 'Remove from saved' : 'Add to saved',
                    icon: Icon(
                      savedHere ? Icons.bookmark : Icons.bookmark_add_outlined,
                      color: accent,
                    ),
                    onPressed: () => toggle(i),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                "${i['state']}   /   ${i['category']}",
                style: const TextStyle(
                  fontSize: 12,
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                i['name'] ?? i['site'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: ink,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                i['title'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              if (i['reportedClose'] != null)
                Text(
                  "Reported deadline • ${nice(DateTime.parse(i['reportedClose']))}",
                  style: const TextStyle(
                    color: Color(0xff915826),
                    fontSize: 13,
                  ),
                ),
              if (open && i['pay'] != null && i['pay'] != i['close'])
                Text(
                  "Pay by ${nice(DateTime.parse(i['pay']))}",
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff92572a),
                  ),
                ),
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: open ? mint : bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        open
                            ? "Apply by ${nice(DateTime.parse(i['close']))}"
                            : status(i),
                        style: const TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.arrow_outward, size: 19, color: accent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!ready || page == 4) return Scaffold(body: SafeArea(child: setup()));
    final all = List<RowData>.from(data?['items'] ?? [])
        .where((i) => !expired(i))
        .toList();
    final results =
        (page == 3
                ? <RowData>[]
                : page == 2
                ? saved.values
                : all)
            .where(
              (i) =>
                  !expired(i) &&
                  (page == 2 ||
                      (page == 0
                          ? q != '' &&
                                [
                                  i['title'],
                                  i['site'],
                                  i['name'],
                                  i['state'],
                                  i['category'],
                                ].join(' ').toLowerCase().contains(q)
                          : mode == 'For you'
                          ? active(i) && matches(i)
                          : (area == 'All regions' || i['state'] == area) &&
                                (track == 'All categories' ||
                                    i['category'] == track) &&
                                (mode == 'All' ||
                                    (mode == 'Live'
                                        ? active(i)
                                        : !active(i))))),
            )
            .toList();
    int rank(RowData i) => active(i)
        ? 0
        : i['stage'] == 'Applications'
        ? 1
        : i['reportedClose'] != null
        ? 2
        : 3;
    int relevance(RowData item) {
      if (page != 0 || q.isEmpty) return 0;
      final site = item['site'].toString().toLowerCase();
      final name = item['name'].toString().toLowerCase();
      if (site == q || name.startsWith('$q •')) return 0;
      if (q == 'ssc' && site.startsWith('staff selection commission')) return 0;
      if (name.startsWith('$q ')) return 1;
      return 2;
    }

    results.sort((a, b) {
      final match = relevance(a).compareTo(relevance(b));
      if (match != 0) return match;
      final order = rank(a).compareTo(rank(b));
      if (order != 0) return order;
      return (a['close'] ?? a['reportedClose'] ?? '9999').toString().compareTo(
        (b['close'] ?? b['reportedClose'] ?? '9999').toString(),
      );
    });
    final visible = results.take(limit).toList();
    final boards = directory
        .where(
          (b) => page == 0
              ? q.isNotEmpty && boardMatch(b, q)
              : page == 3 &&
                    (filterState == 'All regions' ||
                        filterState == b['state']) &&
                    (kind == 'All types' || kind == b['kind']) &&
                    boardMatch(b, term),
        )
        .toList();
    final form = TextField(
      key: searchKey,
      controller: search,
      onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search exams and organising bodies',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderSide: BorderSide.none,
          borderRadius: BorderRadius.circular(30),
        ),
        suffixIcon: q.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  search.clear();
                  setState(() => q = '');
                },
              ),
      ),
    );
    final unavailable =
        (data?['health'] as Map?)?.entries
            .where((e) => e.value == null)
            .map((e) => e.key)
            .join(', ') ??
        '';
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: mint,
        selectedIndex: page,
        onDestinationSelected: (v) => setState(() {
          page = v;
          limit = 24;
          step = 0;
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            label: 'Exams',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_outlined),
            label: 'Boards',
          ),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Profile'),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: page == 0 && q == ''
                ? Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          brand(),
                          const SizedBox(height: 25),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: form,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      if (page == 0)
                        form
                      else
                        Row(
                          children: [
                            brand(),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Refresh feed',
                              onPressed: () {
                                load();
                                loadBoards();
                              },
                              icon: const Icon(Icons.refresh),
                            ),
                          ],
                        ),
                      if (busy) const LinearProgressIndicator(),
                      const SizedBox(height: 22),
                      heading(
                        page == 3
                            ? 'Boards & portals'
                            : page == 1
                            ? 'Explore exams'
                            : page == 2
                            ? 'Saved notices'
                            : 'Search results',
                      ),
                      if (page == 3) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${directory.length} portals across India • Directory links do not indicate open applications.',
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          initialValue: term,
                          key: const ValueKey('boardSearch'),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Find a board or exam',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              setState(() => term = v.trim().toLowerCase()),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: selectFilter(filterState, [
                                'All regions',
                                'Central',
                                ...regions.skip(1),
                              ], (v) => filterState = v),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: selectFilter(kind, [
                                'All types',
                                'Public service',
                                'Recruitment',
                                'Entrance',
                                'Railways',
                                'School',
                                'Professional',
                              ], (v) => kind = v),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          directoryError
                              ? 'Directory unavailable. Tap refresh.'
                              : '${boards.length} matching portals',
                        ),
                      ],
                      if (page == 1) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${results.length} listings   •   ${results.where(active).length} live   •   ${online ? "Firebase" : "Saved snapshot"}',
                          style: const TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 7,
                          children: [
                            for (final s in [
                              'All',
                              'For you',
                              'Live',
                              'Notices',
                            ])
                              ChoiceChip(
                                showCheckmark: false,
                                selectedColor: ink,
                                labelStyle: TextStyle(
                                  color: mode == s ? Colors.white : ink,
                                ),
                                label: Text(s),
                                selected: mode == s,
                                onSelected: (_) => setState(() {
                                  mode = s;
                                  limit = 24;
                                }),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (page == 1 && mode != 'For you') ...[
                        Row(
                          children: [
                            Expanded(
                              child: selectFilter(
                                area,
                                [
                                  'All regions',
                                  'Central',
                                  ...regions.skip(1),
                                  'Other',
                                ],
                                (v) {
                                  area = v;
                                  limit = 24;
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: selectFilter(
                                track,
                                ['All categories', 'Jobs', 'Entrance'],
                                (v) {
                                  track = v;
                                  limit = 24;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          mode == 'Live' ? 'LIVE means applications are open.' : 'Check dates means the listing needs official confirmation.',
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 13,
                          ),
                        ),
                        if (area != 'All regions' && area != 'Other')
                          TextButton.icon(
                            onPressed: () => setState(() {
                              page = 3;
                              filterState = area;
                              kind = 'All types';
                              term = '';
                            }),
                            icon: const Icon(Icons.account_balance_outlined),
                            label: Text('Browse $area portals'),
                          ),
                      ],
                      if (message != '' || stale || unavailable != '')
                        Text(
                          "$message ${stale ? 'Refresh needed. Open dates hidden.' : ''} ${unavailable.isEmpty ? '' : 'Unavailable: $unavailable'}",
                          style: const TextStyle(color: Colors.deepOrange),
                        ),
                      if (page == 1 && mode == 'For you')
                        const Text(
                          'LIVE means applications are open. Matches use your education level. Check subject, age and experience rules before applying.',
                          style: TextStyle(color: Colors.black54, fontSize: 13),
                        ),
                      const SizedBox(height: 16),
                      if (results.isEmpty && boards.isEmpty && !busy)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 44),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.inbox_outlined,
                                size: 42,
                                color: accent,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                page == 2
                                    ? 'Tap the bookmark on a card to save it.'
                                    : page == 0 || page == 3
                                    ? 'No matches found.'
                                    : 'No confirmed openings match this view.',
                                textAlign: TextAlign.center,
                              ),
                              if (page == 1)
                                TextButton(
                                  onPressed: () => setState(() {
                                    mode = 'All';
                                    area = 'All regions';
                                    track = 'All categories';
                                  }),
                                  child: const Text('Browse all notices'),
                                ),
                            ],
                          ),
                        ),
                      LayoutBuilder(
                        builder: (c, b) {
                          final count = b.maxWidth > 850
                              ? 3
                              : b.maxWidth > 590
                              ? 2
                              : 1;
                          return Wrap(
                            spacing: 14,
                            runSpacing: 14,
                            children: [
                              for (final i in visible)
                                SizedBox(
                                  width:
                                      (b.maxWidth - 14 * (count - 1)) / count,
                                  child: tile(i),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      if (results.length > limit)
                        OutlinedButton(
                          onPressed: () => setState(() => limit += 24),
                          child: Text(
                            'Show more • ${results.length - limit} remaining',
                          ),
                        ),
                      if (boards.isNotEmpty) ...[
                        if (page == 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 15),
                            child: Text(
                              'Boards & portals',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 19,
                              ),
                            ),
                          ),
                        LayoutBuilder(
                          builder: (c, b) {
                            final n = b.maxWidth > 850
                                ? 3
                                : b.maxWidth > 590
                                ? 2
                                : 1;
                            return Wrap(
                              spacing: 14,
                              runSpacing: 14,
                              children: [
                                for (final board in boards)
                                  SizedBox(
                                    width: (b.maxWidth - 14 * (n - 1)) / n,
                                    child: boardTile(board),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                      if (page != 3 && data != null)
                        Text(
                          "Last check ${data!['checked'].substring(0, 16).replaceAll('T', ' ')} IST   •   Independent pilot",
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
