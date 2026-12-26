// Web platform adapter for browser storage and calendar downloads.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'status.dart';
import 'exams.dart';
import 'groups.dart';

import 'dart:convert';
import 'dart:html' as html;
import 'dart:js' as js;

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
  String area = 'All regions', track = 'Jobs';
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

  Map<String, dynamic> marks = {};
  Map<String, dynamic> wikiMarks = {};
  Future<void> loadMarks() async {
    await Future.wait(
      ['logos.json', 'wikimedia.json', 'more-marks.json'].map((file) async {
        try {
          final data = jsonDecode(await html.HttpRequest.getString(file));
          if (mounted)
            setState(() {
              if (file != 'wikimedia.json') {
                marks = {...marks, ...Map<String, dynamic>.from(data)};
              } else {
                wikiMarks = data;
              }
            });
        } catch (_) {}
      }),
    );
  }

  String? authorityKey(RowData r) {
    final site = r['site'];
    final name = r['name'].toString();
    if (site == 'Railway RRB' || name.startsWith('Railway RRB •'))
      return 'indianrailways.gov.in';
    if (site == 'CBSE') return 'www.cbse.gov.in';
    if (site == 'SSC' || name.startsWith('SSC •')) return 'ssc.gov.in';
    if (site == 'SSC' ||
        site.toString().startsWith('Staff Selection Commission'))
      return 'ssc.gov.in';
    if (site == 'IITs and IISc' && name.contains('GATE'))
      return 'gate2027.iitm.ac.in';
    if (site == 'CBSE') return 'www.cbse.gov.in';
    if (site == 'Jharkhand PSC') return 'www.jpsc.gov.in';
    if (site == 'State CET Cell') return 'cetcell.mahacet.org';
    if (site == 'NIFT') return 'nift.ac.in';
    if (site == 'Indian Army' || name.startsWith('Indian Army •'))
      return 'joinindianarmy.nic.in';
    if (site == 'IBPS' || name.startsWith('IBPS •')) return 'www.ibps.in';
    if (site == 'UPSC' || name.startsWith('UPSC •')) return 'upsc.gov.in';
    if (publisher(r)) {
      return const {
        'NHPC': 'www.nhpcindia.com',
        'IOCL': 'iocl.com',
        'NTPC': 'careers.ntpc.co.in',
        'BHEL': 'careers.bhel.in',
        'SBI': 'sbi.co.in',
        'ISRO': 'www.isro.gov.in',
        'GAIL': 'gailonline.com',
        'HPCL': 'www.hindustanpetroleum.com',
        'BPCL': 'www.bharatpetroleum.in',
      }[name.split(' ').first];
    }
    return null;
  }

  Widget mark(RowData r, {IconData icon = Icons.account_balance_outlined}) {
    final fallback = CircleAvatar(
      radius: 15,
      backgroundColor: mint,
      child: Icon(icon, size: 17, color: accent),
    );
    if (['NTA', 'BPSC'].contains(r['site']))
      return Image.network(
        "${r['site'].toLowerCase()}.png",
        width: 30,
        height: 30,
        errorBuilder: (_, __, ___) => fallback,
      );
    final hosts = <String>[
      if (authorityKey(r) != null) authorityKey(r)!,
      for (final u in [
        r['origin'],
        if (!publisher(r)) r['url'],
        for (final l in r['officialLinks'] ?? []) l['url'],
      ])
        if (u is String) Uri.tryParse(u)?.host ?? '',
    ];
    for (final source in [marks, wikiMarks]) {
      for (final host in hosts) {
        final key = host.replaceFirst(RegExp(r'^www\.'), '');
        final alias =
            source == marks &&
                (key.startsWith('rrb') ||
                    key.endsWith('.indianrailways.gov.in'))
            ? 'indianrailways.gov.in'
            : source == marks &&
                  const [
                    'sscwr.net',
                    'sscnwr.org',
                    'ssc-cr.org',
                    'sscner.org.in',
                    'sscmpr.org',
                    'ssckkr.kar.nic.in',
                  ].contains(key)
            ? 'ssc.gov.in'
            : null;
        final raw =
            source[host] ?? source[key] ?? source['www.$key'] ?? source[alias];
        if (raw is! String) continue;
        return Image.memory(
          base64Decode(raw),
          width: 30,
          height: 30,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => fallback,
        );
      }
    }
    final label =
        (r['employer'] ??
                (publisher(r) ? r['name'] : r['site']) ??
                r['name'] ??
                '')
            .toString();
    final words = label
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isNotEmpty) {
      final letters =
          words.first.length <= 5 && words.first == words.first.toUpperCase()
          ? words.first
          : words.take(3).map((w) => w[0]).join().toUpperCase();
      return CircleAvatar(
        radius: 15,
        backgroundColor: mint,
        child: Text(
          letters,
          style: TextStyle(
            fontSize: letters.length > 3 ? 8 : 11,
            fontWeight: FontWeight.bold,
            color: accent,
          ),
        ),
      );
    }
    return fallback;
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
                  mark(b, icon: icon),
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

  List<RowData> cards = [];
  final saved = <String, RowData>{};
  final search = TextEditingController();
  @override
  void initState() {
    super.initState();
    html.window.addEventListener('radar-alert', (_) {
      if (!mounted) return;
      setState(() {
        pushBusy = false;
        alerts = html.window.localStorage['alerts'] == 'on';
        pushMessage = js.context['radarMessage'] ?? '';
      });
    });
    try {
      final cache = html.window.localStorage;
      displayName = cache['displayName'] ?? '';
      avatar = int.tryParse(cache['avatar'] ?? '') ?? 0;
      location = cache['homeState'] ?? '';
      alerts = cache['alerts'] == 'on';
      if (cache['profile2'] != null) {
        final p = jsonDecode(cache['profile2']!);
        role = p[0];
        level = p[1];
        scope = p[2];
        region = p[3];
        if (location.isEmpty && region != 'All states') location = region;
        interests = p.length > 4 ? Set<String>.from(p[4]) : <String>{};
        applyProfile();
        ready = true;
      }
      if (cache['feed'] != null) {
        data = jsonDecode(cache['feed']!);
        cards = groupCards(
          List<RowData>.from(data!['items']),
          data!['results'] ?? {},
        );
      }
      for (final i in jsonDecode(cache['saved'] ?? '[]')) {
        saved[examKey(i)] = i;
      }
      if (cards.isNotEmpty) refreshSaved(saved, cards, now);
      if (ready && html.window.location.hash == '#saved') page = 2;
    } catch (_) {
      message = 'Browser storage is unavailable.';
    }
    load();
    loadBoards();
    loadMarks();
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
      if (alerts) syncAlerts();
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
      cards = groupCards(List<RowData>.from(d['items']), d['results'] ?? {});
      refreshSaved(saved, cards, now);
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
    if (saved.containsKey(examKey(i))) {
      saved.remove(examKey(i));
    } else {
      saved[examKey(i)] = {...i, 'readVersion': revision(i)};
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
    final links = officialLinks(i, authorityHosts);
    final subject = headline(i).replaceAll(RegExp(r'[\\\r\n;,]'), ' ');
    final event = [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//ExamRadar//India//EN',
      'BEGIN:VEVENT',
      'UID:${stamp(time)}-${i['url'].hashCode}@examradar',
      'DTSTAMP:${stamp(DateTime.now())}',
      'DTSTART:${stamp(time)}',
      'DTEND:${stamp(time.add(const Duration(minutes: 15)))}',
      'SUMMARY:ExamRadar - $subject',
      'DESCRIPTION:Review the official notice before applying.',
      if (links.isNotEmpty) 'URL:${links.keys.first}',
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
      ..download = 'ExamRadar-reminder.ics'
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

  Set<String> get authorityHosts =>
      directory.map((b) => Uri.parse(b['url']).host).toSet();
  String caption(RowData i) {
    if (i['employer'] != null) return i['employer'];
    if (!publisher(i)) return i['site'];
    final parts = i['name'].toString().split(' • ');
    if (parts.length > 1) return parts.first;
    final urls = officialLinks(i, authorityHosts);
    return urls.isEmpty
        ? examTrack(i)
        : Uri.parse(urls.keys.first).host.replaceFirst('www.', '');
  }

  String headline(RowData i) {
    final n = i['name'].toString();
    final parts = n.split(' • ');
    final name = parts.length > 1 && parts.first == caption(i)
        ? parts.skip(1).join(' • ')
        : n;
    return name
        .replaceAll(RegExp(r'\s*[–-]?\s*Apply Here$', caseSensitive: false), '')
        .trim();
  }

  String dateLabel(dynamic value) {
    final d = DateTime.tryParse('$value');
    return d == null ? '$value' : nice(d);
  }

  List<String?> progress(RowData i) {
    final values = milestones(i, now);
    final nextCycle = now.month >= 9 ? now.year + 1 : now.year;
    for (final n in noticesOf(i)) {
      if (n['unverified'] == true ||
          n['archive'] == true ||
          n['cached'] == true)
        continue;
      final t = n['title'].toString();
      if (i['sourceType'] == 'guide' && !t.contains(nextCycle.toString()))
        continue;
      if (RegExp(
        r'inviting online application|extension of (?:the )?(?:registration|last date.*application)|re-opening of correction window',
        caseSensitive: false,
      ).hasMatch(t)) {
        values[0] ??= 'Announced';
      }
      final next = milestones(n, now);
      for (int k = 0; k < 4; k++) {
        values[k] ??= next[k];
      }
      if (n['stage'] == 'Result' &&
          RegExp(
            r'declaration of (?:the )?result|result(?:s)? (?:announced|declared)|declares the result',
            caseSensitive: false,
          ).hasMatch(t))
        values[3] ??= 'Declared';
    }
    if (data?['results']?[i['id']] != null)
      values[3] = data!['results'][i['id']];
    return values;
  }

  Widget timeline(RowData i) {
    final values = progress(i);
    return Row(
      children: [
        for (int k = 0; k < 4; k++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                children: [
                  Container(
                    height: 5,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      color: values[k] == null
                          ? const Color(0xffe0e9e6)
                          : accent,
                    ),
                  ),
                  const SizedBox(height: 7),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      stages[k],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: values[k] == null
                            ? const Color(0xff647773)
                            : accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> chooseReminder(RowData i) async {
    final local = DateTime.now();
    final end =
        DateTime.tryParse("${i['deadline'] ?? ''}")?.toLocal() ??
        DateTime.tryParse("${i['close']}T23:59:00+05:30")?.toLocal();
    final before = end?.subtract(const Duration(days: 1));
    final tomorrow = DateTime(local.year, local.month, local.day + 1, 9);
    final task = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading('Add a reminder'),
                const SizedBox(height: 8),
                Text(headline(i), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 12),
                if (before != null && before.isAfter(local) && active(i))
                  ListTile(
                    leading: const Icon(Icons.event_available),
                    title: const Text('One day before closing'),
                    subtitle: Text(
                      '${nice(before)} · ${TimeOfDay.fromDateTime(before).format(c)}',
                    ),
                    onTap: () => Navigator.pop(c, 'before'),
                  ),
                ListTile(
                  leading: const Icon(Icons.wb_sunny_outlined),
                  title: const Text('Tomorrow at 9 AM'),
                  subtitle: Text(nice(tomorrow)),
                  onTap: () => Navigator.pop(c, 'tomorrow'),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_calendar_outlined),
                  title: const Text('Pick a date and time'),
                  onTap: () => Navigator.pop(c, 'custom'),
                ),
                const Text(
                  'Times use your device clock. Import the downloaded calendar file to activate the alert.',
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (task == null || !mounted) return;
    DateTime when = task == 'before' ? before! : tomorrow;
    if (task == 'custom') {
      final day = await showDatePicker(
        context: context,
        initialDate: tomorrow,
        firstDate: local,
        lastDate: DateTime(local.year + 5),
      );
      if (day == null || !mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: const TimeOfDay(hour: 9, minute: 0),
      );
      if (time == null || !mounted) return;
      when = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    }
    if (!when.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a time in the future.')),
      );
      return;
    }
    remind(i, when);
  }

  Future<void> details(RowData i) async {
    final item = saved[examKey(i)];
    final unread = Set<String>.from(item?['readVersion'] ?? revision(i));
    if (item != null) {
      setState(() {
        item['readVersion'] = revision(item);
        persist();
      });
    }
    final links = officialLinks(i, authorityHosts);
    final values = progress(i);
    final notes = noticesOf(i);

    final hosts = authorityHosts;
    final showHistory = i['sourceType'] == 'guide' || notes.length > 1;
    final portal = i['sourceType'] == 'guide' && links.containsKey(i['url'])
        ? i['url'] as String
        : null;
    if (portal != null) links.remove(portal);
    if (showHistory && i['sourceType'] != 'guide') links.remove(i['url']);
    int order(RowData n) => n['archive'] == true
        ? 5
        : !unread.contains(noticeCode(n))
        ? 0
        : [
            'Correction',
            'Extension',
            'Admit card',
            'Schedule',
            'Result',
            'Exam city',
          ].contains(n['stage'])
        ? 1
        : n['stage'] == 'Information'
        ? 4
        : 2;
    notes.sort((a, b) {
      final cmp = order(a).compareTo(order(b));
      return cmp != 0
          ? cmp
          : (b['seen'] ?? '').toString().compareTo(a['seen'] ?? '');
    });
    final end = DateTime.tryParse('${i['deadline']}')
        ?.toUtc()
        .add(const Duration(minutes: 330));
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
        scrollable: true,
        backgroundColor: Colors.white,
        title: Text(
          '${caption(i)} · ${i['state']}',
          style: const TextStyle(color: accent, fontSize: 15),
        ),
        content: SizedBox(
          width: 475,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                i['title'],
                style: const TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              if (publisher(i))
                const Text(
                  'Unconfirmed update. Check the official notice for dates and eligibility.',
                ),
              if (!publisher(i))
                Text(
                  i['examDate'] != null ? 'Exam scheduled' : status(i),
                  style: const TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (i['status'] == 'Stale' ||
                  (i['status'] ?? '').toString().startsWith('Cached'))
                const Text('Saved copy. Check for changes.'),
              if (i['rounds'] != null) roundList(i),
              if (i['employer'] != null)
                Text(
                  i['employer'],
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              if (i['reportedPosts'] != null)
                Text("Reported openings · ${i['reportedPosts']} (unverified)"),
              if (i['sector']?.toString().endsWith('PSU') == true &&
                  i['detail'] == null)
                Text(
                  "Qualification · ${(i['level'] ?? 0) > 0 ? levels[i['level']] : 'Confirm in the official advertisement'}",
                ),
              if (i['reportedClose'] != null)
                Text("Unconfirmed deadline · ${dateLabel(i['reportedClose'])}"),
              if (i['opens'] != null)
                Text("Registration opens · ${dateLabel(i['opens'])}"),
              if (i['close'] != null)
                Text(
                  "Apply by · ${dateLabel(i['close'])}${end == null ? '' : ' · ${end.toIso8601String().substring(11, 16)} IST'}",
                ),
              if (i['pay'] != null)
                Text("Fee payment · ${dateLabel(i['pay'])}"),
              for (final field in ['exam', 'detail', 'eligibility'])
                if (i[field] != null && !publisher(i))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(i[field], style: const TextStyle(height: 1.4)),
                  ),
              const Divider(height: 30),
              if (i['rounds'] == null)
                for (int k = 0; k < 4; k++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(
                          values[k] == null
                              ? Icons.radio_button_unchecked
                              : Icons.check_circle,
                          size: 17,
                          color: values[k] == null ? Colors.black38 : accent,
                        ),
                        const SizedBox(width: 7),
                        Text(stages[k]),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            values[k] == null
                                ? 'Unconfirmed'
                                : dateLabel(values[k]),
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
              const Divider(height: 28),
              if (portal != null)
                TextButton.icon(
                  onPressed: () =>
                      html.window.open(portal, '_blank', 'noopener,noreferrer'),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Official exam portal'),
                ),
              if (showHistory) ...[
                Text(
                  'Exam notices (${notes.length})',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: ink,
                  ),
                ),
                if (notes.isEmpty)
                  const Text('No official notices have been matched yet.'),
                if (i['sourceType'] == 'guide' && i['portalCheck'] == null)
                  const Text(
                    'Showing previously checked references. Check the portal for changes.',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                for (final n in notes)
                  if (officialLinks({'url': n['url']}, hosts).isNotEmpty)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        "${n['archive'] == true
                            ? 'Earlier cycle · '
                            : !unread.contains(noticeCode(n))
                            ? 'NEW · '
                            : ''}${n['stage'] ?? 'Notice'}${n['cached'] == true ? ' · Saved copy' : ''}",
                        style: const TextStyle(
                          fontSize: 13,
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        n['title'],
                        style: const TextStyle(
                          color: ink,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                      trailing: const Icon(Icons.open_in_new, size: 17),
                      onTap: () => html.window.open(
                        n['url'],
                        '_blank',
                        'noopener,noreferrer',
                      ),
                    ),
                const Divider(height: 22),
              ],
              if (links.isEmpty && !showHistory)
                const Text(
                  'Official link pending. Check the Boards tab for the organising body.',
                ),
              for (final entry in links.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    entry.value,
                    style: const TextStyle(
                      color: accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    entry.key.split('://').last.split('#').first,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => html.window.open(
                    entry.key,
                    '_blank',
                    'noopener,noreferrer',
                  ),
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
            icon: const Icon(Icons.notifications_none, size: 18),
            label: const Text('Remind me'),
            onPressed: () {
              Navigator.pop(c);
              chooseReminder(i);
            },
          ),
        ],
      ),
    );
  }

  Widget tile(RowData i) {
    final live = active(i);
    final bookmarked = saved.containsKey(examKey(i));
    final unread = bookmarked && hasUpdates(saved[examKey(i)]!);
    final count = noticesOf(i).length;
    final grouped = i['sourceType'] == 'guide' || count > 1;
    final label = live
        ? 'LIVE'
        : i['rounds'] != null
        ? 'Stages'
        : i['resultDate'] != null
        ? 'Result declared'
        : i['examDate'] != null
        ? 'Scheduled'
        : !student && (i['level'] ?? 0) == 0
        ? 'Check eligibility'
        : publisher(i)
        ? 'Check dates'
        : status(i);
    final subtitle =
        i['close'] != null &&
            !stale &&
            status(i) != 'Closed' &&
            status(i) != 'Check updates'
        ? status(i) == 'Upcoming'
              ? "Opens ${dateLabel(i['opens'])}"
              : "Closes ${dateLabel(i['close'])}"
        : i['sourceType'] == 'guide'
        ? (i['examDate'] != null
              ? 'Exam · ${dateLabel(i['examDate'])}'
              : i['level'] == 1
              ? 'Diploma'
              : i['level'] == 2
              ? 'Undergraduate'
              : 'Postgraduate')
        : i['sector'] ?? examTrack(i);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xffdfeae6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => details(i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  mark(i),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "${caption(i)}  ·  ${i['state']}",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (unread)
                    const Text(
                      'NEW',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: accent,
                        fontSize: 11,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Share exam',
                    onPressed: () => shareExam(i),
                    icon: const Icon(
                      Icons.ios_share_rounded,
                      size: 20,
                      color: accent,
                    ),
                  ),
                  IconButton(
                    tooltip: bookmarked ? 'Remove bookmark' : 'Save exam',
                    onPressed: () => toggle(i),
                    icon: Icon(
                      bookmarked ? Icons.bookmark : Icons.bookmark_border,
                      color: accent,
                      size: 21,
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 48,
                child: Text(
                  headline(i),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 18,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Flexible(
                    child: Container(
                      decoration: BoxDecoration(
                        color: live ? accent : mint,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: live ? Colors.white : ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (i['rounds'] != null) roundList(i) else timeline(i),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => chooseReminder(i),
                    icon: const Icon(Icons.notifications_none, size: 18),
                    label: const Text('Remind me'),
                  ),
                  TextButton(
                    onPressed: () => details(i),
                    child: Text(
                      grouped && count > 0
                          ? '$count notice${count == 1 ? '' : 's'}'
                          : 'Details',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  final searchKey = GlobalKey();
  int page = 0, step = 0, level = -1;
  String role = '', scope = '', region = '', mode = 'For you';
  Set<String> interests = {};
  bool unknown = false;
  bool get student => role == 'Student';
  String get preferenceSummary => [
    levels[level],
    scope == 'Central'
        ? 'Central'
        : scope == 'State'
        ? region
        : 'Central + $region',
    if (student) interests.isEmpty ? 'All fields' : interests.join(', '),
  ].join('  ·  ');
  void editProfile() => setState(() {
    editing = true;
    original = [
      role,
      level,
      scope,
      region,
      {...interests},
    ];
    page = 4;
    step = 0;
  });
  List<dynamic>? original;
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
      storeIdentity();
      html.window.localStorage['profile2'] = jsonEncode([
        role,
        level,
        scope,
        region,
        student ? interests.toList() : <String>[],
      ]);
    } catch (_) {
      message = 'Preferences saved for this session only.';
    }
    setState(() {
      ready = true;
      editing = false;
      page = 0;
      applyProfile();
    });
  }

  void applyProfile() {
    mode = 'For you';
    track = student ? 'College entrance' : 'Jobs';
    area = scope == 'State' && region != 'All states'
        ? region
        : scope == 'Central'
        ? 'Central'
        : 'All regions';
    q = '';
    search.clear();
    unknown = false;
    limit = 24;
    if (!student) interests.clear();
  }

  bool matches(RowData i) => selectedRegion(i, scope, region);
  bool expired(RowData i) {
    final result = data?['results']?[i['id']] ?? i['resultDate'];
    return result != null &&
        !now.isBefore(
          DateTime.parse(result + 'T00:00:00Z').add(const Duration(days: 15)),
        );
  }

  Widget brand() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network('app-icon.png', width: 42, height: 42),
      ),
      const SizedBox(width: 10),
      const Text(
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
  bool editing = false, alerts = false, pushBusy = false;
  String displayName = '', location = '', pushMessage = '';
  int avatar = 0;
  static const labels = [
    'Glasses',
    'Side part',
    'Curls',
    'Turban',
    'Top knot',
    'Beard',
  ];
  Widget portrait(double radius, [int? index]) {
    final k = index ?? avatar;
    final raw = marks['face$k'];
    return CircleAvatar(
      radius: radius,
      backgroundColor: mint,
      backgroundImage: raw == null ? null : MemoryImage(base64Decode(raw)),
      child: raw == null ? const Icon(Icons.person_outline) : null,
    );
  }

  Widget roundList(RowData i) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xffeff7f4),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        for (final item in i['rounds'])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.event_outlined, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item[0],
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(
                  item[1],
                  style: const TextStyle(color: accent, fontSize: 13),
                ),
              ],
            ),
          ),
      ],
    ),
  );
  void storeIdentity() {
    final cache = html.window.localStorage;
    cache['displayName'] = displayName.trim();
    cache['homeState'] = location;
    cache['avatar'] = avatar.toString();
  }

  Widget identity() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Your avatar', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (int k = 0; k < labels.length; k++)
            Semantics(
              button: true,
              selected: avatar == k,
              label: labels[k],
              child: InkWell(
                onTap: () => setState(() => avatar = k),
                customBorder: const CircleBorder(),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 2,
                      color: k == avatar ? accent : Colors.transparent,
                    ),
                  ),
                  child: portrait(18, k),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      TextFormField(
        initialValue: displayName,
        textCapitalization: TextCapitalization.words,
        maxLength: 36,
        decoration: const InputDecoration(
          labelText: 'Display name',
          hintText: 'Your name',
          border: OutlineInputBorder(),
          prefixIcon: Icon(Icons.person_outline),
        ),
        onChanged: (v) => displayName = v,
      ),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: location,
        decoration: const InputDecoration(
          labelText: 'Home state or union territory',
          prefixIcon: Icon(Icons.place_outlined),
          border: OutlineInputBorder(),
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('Prefer not to say')),
          for (final st in regions.skip(1))
            DropdownMenuItem(
              value: st,
              child: Text(st, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => setState(() => location = v ?? ''),
      ),
      const SizedBox(height: 8),
      const Text(
        'Private to this browser. Your exam region is set separately.',
        style: TextStyle(fontSize: 12, color: Colors.black54),
      ),
    ],
  );
  void syncAlerts({bool? enable}) {
    final keys = [for (final row in saved.values) row['id'] ?? row['url']];
    js.context.callMethod('radarAlerts', [
      enable == null
          ? 'sync'
          : enable
          ? 'on'
          : 'off',
      jsonEncode(keys),
    ]);
  }

  Widget alertPanel() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Saved exam alerts',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          secondary: const Icon(
            Icons.notifications_active_outlined,
            color: accent,
          ),
          value: alerts,
          onChanged: pushBusy
              ? null
              : (v) {
                  setState(() {
                    pushBusy = true;
                    pushMessage = v ? 'Connecting…' : 'Turning off…';
                  });
                  syncAlerts(enable: v);
                },
        ),
        const Text(
          'Get a browser notification when a saved exam changes. Checked about every three hours. Only your push subscription and exam references are sent.',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        if (pushMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              pushMessage,
              style: const TextStyle(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    ),
  );
  Widget profileView() => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 550),
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            heading('Profile'),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: ink,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: mint,
                    ),
                    child: portrait(29),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName.trim().isEmpty
                              ? 'Your profile'
                              : displayName.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [role, if (location.isNotEmpty) location].join(' · '),
                          style: const TextStyle(color: mint),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  identity(),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        try {
                          storeIdentity();
                          setState(() => displayName = displayName.trim());
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Profile saved on this device.'),
                            ),
                          );
                        } catch (_) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not save. Check browser storage.',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('Save profile'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: const Icon(Icons.tune, color: accent),
                title: const Text('Exam preferences'),
                subtitle: Text(preferenceSummary),
                trailing: const Icon(Icons.chevron_right),
                onTap: editProfile,
              ),
            ),
            const SizedBox(height: 14),
            alertPanel(),
            const SizedBox(height: 22),
          ],
        ),
      ),
    ),
  );
  void shareExam(RowData i) {
    final links = officialLinks(i, authorityHosts);
    String? url = links.keys.isEmpty ? null : links.keys.first;
    if (links.containsKey(i['apply'])) url = i['apply'];
    if (i['sourceType'] == 'guide' && links.containsKey(i['url']))
      url = i['url'];
    var org = caption(i);
    final host =
        authorityKey(i) ?? (url == null ? null : Uri.tryParse(url)?.host);
    if (publisher(i)) {
      for (final b in directory) {
        if (Uri.tryParse(b['url'])?.host == host) {
          org = b['name'];
          break;
        }
      }
    }
    final dates = <List<String>>[
      for (final r in i['rounds'] ?? []) List<String>.from(r),
    ];
    if (!publisher(i) && !['Stale', 'Review required'].contains(i['status'])) {
      for (final entry in const {
        'opens': 'Registration starts',
        'close': 'Registration closes',
        'examDate': 'Exam date',
        'admitDate': 'Admit card',
        'resultDate': 'Result',
      }.entries) {
        if (i[entry.key] != null)
          dates.add([entry.value, dateLabel(i[entry.key])]);
      }
      if (i['examDate'] == null && i['exam'] != null)
        dates.add(['Exam', i['exam'].toString()]);
    }
    js.context.callMethod('radarShare', [
      jsonEncode({
        'name': headline(i),
        'org': org == 'Jobs' ? 'Authority unconfirmed' : org,
        'state': i['state'],
        'stage': status(i),
        'dates': dates,
        'url': url,
        'asOf': data?['checked']?.substring(0, 10),
      }),
    ]);
  }

  Widget setup() {
    final locationStep = student ? 3 : 2;
    final last = locationStep + (ready ? 0 : 1);
    final ok = step == 0
        ? role != ''
        : step == 1
        ? level >= 0
        : step != locationStep ||
              scope != '' && (scope == 'Central' || region != '');
    return Center(
      child: SingleChildScrollView(
        key: ValueKey(step),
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
                      onPressed: () => setState(() {
                        final p = original!;
                        role = p[0];
                        level = p[1];
                        scope = p[2];
                        region = p[3];
                        interests = p.length > 4
                            ? Set<String>.from(p[4])
                            : <String>{};
                        editing = false;
                        page = 4;
                      }),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  for (int k = 0; k <= last; k++)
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
                'STEP ${step + 1} OF ${last + 1}',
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
                  if (student) 'What do you want to study?',
                  'Where are you looking?',
                  if (!ready) 'Make it yours',
                ][step],
              ),
              const SizedBox(height: 7),
              Text(
                [
                  'Choose your focus. You can change it anytime.',
                  'Select the highest level you have completed.',
                  if (student)
                    'Choose one or more fields, or keep all fields selected.',
                  'Choose central exams, state exams or both.',
                  if (!ready) 'Choose an avatar, a name and your home state. You can edit these later.',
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
              if (student && step == 2)
                Wrap(
                  spacing: 8,
                  runSpacing: 7,
                  children: [
                    FilterChip(
                      label: const Text('All fields'),
                      selected: interests.isEmpty,
                      selectedColor: mint,
                      onSelected: (_) => setState(() => interests.clear()),
                    ),
                    for (final field in fieldsOfStudy)
                      FilterChip(
                        label: Text(field),
                        selected: interests.contains(field),
                        selectedColor: mint,
                        onSelected: (v) => setState(() {
                          if (v) {
                            interests.add(field);
                          } else {
                            interests.remove(field);
                          }
                        }),
                      ),
                  ],
                ),
              if (step == locationStep) ...[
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
                    onChanged: (v) => setState(() {
                      region = v!;
                      if (!ready && v != "All states") location = v;
                    }),
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Your exams will open with these filters. You can browse other exams anytime.',
                  style: TextStyle(color: Colors.black54),
                ),
              ],
              if (step == last && !ready) ...[
                identity(),
                const SizedBox(height: 16),
                alertPanel(),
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
                          : step == last
                          ? finish
                          : () => setState(() => step++),
                      child: Text(step == last ? 'Show my exams' : 'Continue'),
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

  @override
  Widget build(BuildContext context) {
    if (!ready || editing) return Scaffold(body: SafeArea(child: setup()));
    final all = cards.where((i) => !expired(i)).toList();
    final candidates = page == 3
        ? <RowData>[]
        : page == 2
        ? saved.values
        : all;
    const sectors = [
      'State PCS',
      'Staff selection',
      'Judiciary',
      'State PSU',
      'Central PSU',
    ];
    final sectorMode = page == 1 && sectors.contains(mode);
    final pending = <RowData>[];
    final results = candidates.map((i) => saved[examKey(i)] ?? i).where((i) {
      final unspecified = (i['level'] ?? 0) == 0;
      if (expired(i) ||
          !eligibleAudience(
            i,
            role,
            level,
            interests,
            unknown:
                page == 2 ||
                page == 0 ||
                sectorMode ||
                (page == 1 && mode != 'For you' && unknown),
          ))
        return false;
      if (page == 2) return true;
      if (page == 0 || mode == 'For you') {
        if (!matches(i) || (status(i) == 'Closed' && noticesOf(i).length < 2))
          return false;
        if (page == 0 &&
            q.isNotEmpty &&
            ![
              i['title'],
              caption(i),
              i['sector'],
              if (i['rounds'] != null) i['rounds'].toString(),
              if (i['name'] == 'SSC CHSL 2026') 'ghsl chsl tier 2 tier 1',
              if (i['state'] == 'Gujarat') 'Gujrat',
              i['name'],
              i['state'],
              ...fieldsFor(i),
              ...noticesOf(i).map((n) => n['title']),
            ].join(' ').toLowerCase().contains(q))
          return false;
        if (!student && unspecified && page == 0) {
          if (i['sector'] != null &&
              officialLinks(i, authorityHosts).isNotEmpty)
            pending.add(i);
          return false;
        }
        return true;
      }
      if (sectorMode && i['sector'] != mode) return false;
      if (area != 'All regions' && i['state'] != area) return false;
      if (mode == 'Live') return active(i);
      if (mode == 'Notices') return noticesOf(i).isNotEmpty;
      if (mode == 'Guides') return i['sourceType'] == 'guide';
      return true;
    }).toList();
    int rank(RowData i) => active(i)
        ? 0
        : i['rounds'] != null
        ? 1
        : i['stage'] == 'Applications'
        ? 1
        : i['sourceType'] == 'guide'
        ? 2
        : i['reportedClose'] != null
        ? 3
        : 4;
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
      if (page == 2 && hasUpdates(a) != hasUpdates(b))
        return hasUpdates(a) ? -1 : 1;
      final match = relevance(a).compareTo(relevance(b));
      if (match != 0) return match;
      final order = rank(a).compareTo(rank(b));
      if (order != 0) return order;
      return (a['close'] ?? a['reportedClose'] ?? '9999').toString().compareTo(
        (b['close'] ?? b['reportedClose'] ?? '9999').toString(),
      );
    });
    final visible = results.take(limit).toList();
    final showPortals =
        !student &&
        (sectorMode ||
            (page == 0 &&
                (q.isNotEmpty ||
                    scope != 'Central' && region != 'All states')));
    bool related(RowData b) {
      if (!showPortals) return false;
      final state = b['state'];
      final tag = b['tags'].toString().toLowerCase();
      final type = b['kind'] == 'Public service' && state != 'Central'
          ? 'State PCS'
          : tag.contains('staff selection') && state != 'Central'
          ? 'Staff selection'
          : b['kind'];
      if (!sectors.contains(type)) return false;
      if (sectorMode)
        return type == mode && (area == 'All regions' || state == area);
      return matches(b) &&
          (q.isEmpty ||
              boardMatch(b, q.replaceAll('gujrat', 'gujarat')) ||
              type.toString().toLowerCase().contains(q));
    }

    final boards = directory
        .where(
          (b) =>
              related(b) ||
              page == 3 &&
                  (filterState == 'All regions' || filterState == b['state']) &&
                  (kind == 'All types' || kind == b['kind']) &&
                  boardMatch(b, term),
        )
        .toList();
    final form = TextField(
      key: searchKey,
      controller: search,
      onChanged: (v) => setState(() {
        q = v.trim().toLowerCase();
        limit = 24;
      }),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: 'Search your exams',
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
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: mint,
        selectedIndex: page,
        onDestinationSelected: (v) => setState(() {
          if (v == 4)
            original = [
              role,
              level,
              scope,
              region,
              {...interests},
            ];
          page = v;
          limit = 24;
          step = 0;
        }),
        destinations: [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            label: 'Exams',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: saved.values.any(hasUpdates),
              child: const Icon(Icons.bookmark_outline),
            ),
            label: 'Saved',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_outlined),
            label: 'Boards',
          ),
          NavigationDestination(icon: portrait(15), label: 'Profile'),
        ],
      ),
      body: page == 4
          ? profileView()
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: ListView(
                    key: ValueKey(page),
                    padding: const EdgeInsets.all(18),
                    children: [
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
                      if (page == 0) ...[const SizedBox(height: 14), form],
                      if (busy) const LinearProgressIndicator(),
                      const SizedBox(height: 22),
                      heading(
                        page == 3
                            ? 'Boards & portals'
                            : page == 1
                            ? 'Explore exams'
                            : page == 2
                            ? 'Saved exams'
                            : q.isEmpty
                            ? 'Curated for you'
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
                                'Judiciary',
                                'State PSU',
                                'Central PSU',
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
                      if (page == 0 || page == 1) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$track  ·  $preferenceSummary',
                                style: const TextStyle(
                                  color: accent,
                                  fontSize: 14,
                                  height: 1.45,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: editProfile,
                              child: const Text('Edit'),
                            ),
                          ],
                        ),
                        if (page == 0 && student)
                          const Text(
                            'Save an exam to follow updates. LIVE means registration is open.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                      ],
                      if (page == 1) ...[
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final s in [
                              'For you',
                              'All',
                              'Live',
                              'Notices',
                              if (student) 'Guides' else ...sectors,
                            ])
                              ChoiceChip(
                                showCheckmark: false,
                                selected: mode == s,
                                label: Text(s),
                                selectedColor: mint,
                                onSelected: (_) => setState(() {
                                  mode = s;
                                  if (s == 'Central PSU') area = 'Central';
                                  if (sectors.contains(s) &&
                                      s != 'Central PSU' &&
                                      area == 'Central')
                                    area =
                                        region.isNotEmpty &&
                                            region != 'All states'
                                        ? region
                                        : 'All regions';
                                  limit = 24;
                                }),
                              ),
                          ],
                        ),
                        if (mode != 'For you') ...[
                          if (!student && !sectorMode)
                            FilterChip(
                              label: const Text(
                                'Include unspecified qualifications',
                              ),
                              selected: unknown,
                              onSelected: (v) => setState(() {
                                unknown = v;
                                limit = 24;
                              }),
                            ),
                          const SizedBox(height: 8),
                          selectFilter(
                            area,
                            [
                              'All regions',
                              'Central',
                              ...regions.skip(1),
                              'Other',
                            ],
                            (s) {
                              area = s;
                              limit = 24;
                            },
                          ),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          "${results.length} listings  ·  ${results.where(active).length} live",
                          style: const TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (message != '' || stale && !busy)
                        Text(
                          "$message ${stale && !busy ? 'Refresh needed. Open dates hidden.' : ''}",
                          style: const TextStyle(color: Colors.deepOrange),
                        ),
                      const SizedBox(height: 14),
                      if (results.isEmpty &&
                          pending.isEmpty &&
                          boards.isEmpty &&
                          !busy)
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
                                    ? 'Save an exam to follow its notices and date changes here.'
                                    : page == 0 && q.isEmpty
                                    ? 'No matching exams right now. Edit your preferences to change what you see.'
                                    : page == 0 || page == 3
                                    ? 'No matches found.'
                                    : 'No matching exams yet. Try another region or check for updates later.',
                                textAlign: TextAlign.center,
                              ),
                              if (page == 0)
                                TextButton(
                                  onPressed: editProfile,
                                  child: const Text('Edit preferences'),
                                ),
                              if (page == 1)
                                TextButton(
                                  onPressed: () => setState(() {
                                    mode = 'All';
                                    area =
                                        scope == 'State' &&
                                            region != 'All states'
                                        ? region
                                        : scope == 'Central'
                                        ? 'Central'
                                        : 'All regions';
                                    limit = 24;
                                  }),
                                  child: const Text('Browse all regions'),
                                ),
                            ],
                          ),
                        ),
                      for (final group in [track])
                        if (visible.any((i) => examTrack(i) == group)) ...[
                          if (page == 2)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: heading(group),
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
                                  for (final i in visible.where(
                                    (r) => examTrack(r) == group,
                                  ))
                                    SizedBox(
                                      width:
                                          (b.maxWidth - 14 * (count - 1)) /
                                          count,
                                      child: tile(i),
                                    ),
                                ],
                              );
                            },
                          ),
                        ],
                      const SizedBox(height: 18),
                      if (results.length > limit)
                        OutlinedButton(
                          onPressed: () => setState(() => limit += 24),
                          child: Text(
                            'Show more • ${results.length - limit} remaining',
                          ),
                        ),
                      if (pending.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Check eligibility · Qualification unconfirmed',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        for (final item in pending.take(limit))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: tile(item),
                          ),
                        if (pending.length > limit)
                          TextButton(
                            onPressed: () => setState(() => limit += 24),
                            child: const Text('More notices'),
                          ),
                      ],
                      if (boards.isNotEmpty) ...[
                        if (page != 3)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 15),
                            child: Text(
                              'Official portals · Check for openings',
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
                      if (page == 3)
                        TextButton(
                          onPressed: () => html.window.open(
                            'logo-credits.html',
                            '_blank',
                            'noopener',
                          ),
                          child: const Text('Wikimedia logo credits'),
                        ),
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
