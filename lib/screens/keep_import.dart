import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../db.dart';
import '../utils.dart';
import '../widgets.dart';

// ---------------- Parser ----------------
class ParsedMember {
  String name = '';
  String email = '';
  String quota = '';
  DateTime? end;
  String note = '';

  String get label => name.isNotEmpty ? name : email;
}

class ParsedProfile {
  ParsedProfile(this.name);
  String name;
  String pin = '';
  final List<ParsedMember> members = [];
}

class ParsedAccount {
  String product = '';
  String plan = '';
  String login = '';
  String password = '';
  String mailPassword = '';
  DateTime? end;
  bool dead = false;
  String style = 'family';
  bool include = true;
  final List<ParsedProfile> profiles = [];
  final List<ParsedMember> members = [];

  List<ParsedMember> get allMembers => [for (final p in profiles) ...p.members, ...members];
  bool get isEmpty => login.isEmpty && profiles.isEmpty && members.isEmpty;
}

final _emailRe = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
final _dateRe = RegExp(r'(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})');
final _durRe = RegExp(r'\b(\d{1,2})\s*(m|mo|month|months|y|yr|year|years|d|day|days)\b', caseSensitive: false);
final _parenRe = RegExp(r'\(([^)]*)\)');
final _mailPassRe = RegExp(r'^\s*mail\s*pass(word)?\s*[:：]\s*(.+)$', caseSensitive: false);
final _passRe = RegExp(r'^\s*[a-z ]{0,15}pass(word)?\s*[:：]\s*(.+)$', caseSensitive: false);
final _profileRe = RegExp(r'^\s*(?:name\s*[:：]\s*)?(profile[\s-]*\d+)\s*[-–—:]?\s*(.*)$', caseSensitive: false);
final _pinRe = RegExp(r'^\s*pin\s*[:：]\s*(\S+)', caseSensitive: false);
final _numberedRe = RegExp(r'^\s*(\d{1,2})\s*[.)]\s*(.*)$');
final _headerRe = RegExp(r'(\d+\s*(tb|gb)\b|\bmonths?\b|\bex\s*[:：])', caseSensitive: false);
final _loginLabelRe = RegExp(r'(mail|email|e-mail|✉️?|gmail|\bid)\s*[:：]', caseSensitive: false);

DateTime? _date(String s) {
  final m = _dateRe.firstMatch(s);
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  var y = int.parse(m.group(3)!);
  if (y < 100) y += 2000;
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  return DateTime(y, mo, d);
}

ParsedMember _member(String text) {
  final m = ParsedMember();
  var rest = text;
  final e = _emailRe.firstMatch(rest);
  if (e != null) {
    m.email = e.group(0)!;
    rest = rest.replaceFirst(m.email, ' ');
  }
  m.end = _date(rest);
  if (m.end != null) rest = rest.replaceFirst(_dateRe, ' ');
  for (final p in _parenRe.allMatches(rest)) {
    final inside = p.group(1)!.trim();
    if (RegExp(r'^\d+$').hasMatch(inside)) {
      m.quota = '$inside GB';
    } else if (RegExp(r'^\d+(\.\d+)?\s*(gb|tb)$', caseSensitive: false).hasMatch(inside)) {
      m.quota = inside.toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    } else if (inside.isNotEmpty) {
      m.note = m.note.isEmpty ? inside : '${m.note}, $inside';
    }
  }
  rest = rest.replaceAll(_parenRe, ' ').replaceAll(RegExp(r'\bex\s*[:：]?', caseSensitive: false), ' ');
  final dur = _durRe.firstMatch(rest);
  if (dur != null) {
    m.note = m.note.isEmpty ? dur.group(0)! : '${m.note}, ${dur.group(0)}';
    rest = rest.replaceFirst(dur.group(0)!, ' ');
  }
  final name = rest.replaceAll(RegExp(r'[^\p{L}\p{N} .\-]', unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (m.email.isEmpty) m.name = name;
  return m;
}

String guessProduct(String text) {
  final t = text.toLowerCase();
  String? find(List<String> keys, String fallback) {
    for (final p in cfg.products) {
      final pl = p.toLowerCase();
      if (keys.any(pl.contains)) return p;
    }
    return fallback;
  }

  if (t.contains('netflix') || RegExp(r'\bnf\b').hasMatch(t)) return find(['netflix'], 'Netflix')!;
  if (t.contains('chatgpt') || RegExp(r'\bgpt\b').hasMatch(t)) return find(['chatgpt', 'gpt'], 'ChatGPT Plus')!;
  if (t.contains('prime')) return find(['prime'], 'Amazon Prime')!;
  if (t.contains('youtube')) return find(['youtube'], 'YouTube Premium')!;
  if (t.contains('quillbot')) return find(['quillbot'], 'QuillBot')!;
  if (t.contains('gemini') || t.contains('storage') || RegExp(r'\d\s*(tb|gb)\b').hasMatch(t)) {
    return find(['google', 'storage', 'gemini'], 'Google One Storage')!;
  }
  return '';
}

List<ParsedAccount> parseKeep(String text) {
  final accounts = <ParsedAccount>[];
  final product = guessProduct(text);
  ParsedAccount start() {
    final a = ParsedAccount()..product = product;
    accounts.add(a);
    return a;
  }

  ParsedAccount? cur;
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final emails = _emailRe.allMatches(line).map((m) => m.group(0)!).toList();
    final numbered = _numberedRe.firstMatch(line);

    if (numbered == null && emails.isEmpty && _headerRe.hasMatch(line) && !_pinRe.hasMatch(line)) {
      if (cur == null || !cur.isEmpty) cur = start();
      cur.plan = line.replaceAll(RegExp(r'[✅❌]'), '').replaceAll(RegExp(r'[-–\s]+$'), '').trim();
      if (line.contains('❌')) cur.dead = true;
      final d = _date(line);
      if (d != null) {
        cur.end = d;
        cur.plan = cur.plan.replaceAll(RegExp(r'\bex\s*[:：].*$', caseSensitive: false), '').trim();
      }
      continue;
    }
    cur ??= start();
    if (line.contains('❌')) cur.dead = true;

    final mp = _mailPassRe.firstMatch(line);
    if (mp != null) {
      cur.mailPassword = mp.group(2)!.trim();
      continue;
    }
    final pm = _profileRe.firstMatch(line);
    if (pm != null) {
      cur.style = 'profiles';
      final name = pm.group(1)!.replaceAll(RegExp(r'\s+'), '-');
      final p = ParsedProfile(name[0].toUpperCase() + name.substring(1));
      for (final tok in pm.group(2)!.split(',')) {
        if (tok.trim().isEmpty) continue;
        p.members.add(_member(tok.trim()));
      }
      cur.profiles.add(p);
      continue;
    }
    final pin = _pinRe.firstMatch(line);
    if (pin != null) {
      if (cur.profiles.isNotEmpty) cur.profiles.last.pin = pin.group(1)!;
      continue;
    }
    final ps = _passRe.firstMatch(line);
    if (ps != null && emails.isEmpty) {
      cur.password = ps.group(2)!.trim();
      continue;
    }
    if (numbered != null) {
      final rest = numbered.group(2)!.trim();
      if (rest.isNotEmpty) cur.members.add(_member(rest));
      continue;
    }
    if (emails.isNotEmpty) {
      final labelled = _loginLabelRe.hasMatch(line) || line.startsWith(emails.first);
      if (cur.login.isEmpty && cur.members.isEmpty && cur.profiles.isEmpty) {
        cur.login = emails.first;
      } else if (labelled && (cur.members.isNotEmpty || cur.profiles.isNotEmpty)) {
        cur = start()..login = emails.first;
      } else {
        cur.members.add(_member(line));
      }
      continue;
    }
    // Other text (titles, rules, "User:") is ignored.
  }

  accounts.removeWhere((a) => a.isEmpty);
  for (final a in accounts) {
    if (a.profiles.isEmpty) {
      final info = cfg.product(a.product);
      a.style = info != null && info.style == 'login' ? 'login' : 'family';
    }
  }
  return accounts;
}

// ---------------- Screen ----------------
class KeepImportPage extends StatefulWidget {
  const KeepImportPage({super.key});

  @override
  State<KeepImportPage> createState() => _KeepImportPageState();
}

class _KeepImportPageState extends State<KeepImportPage> {
  final text = TextEditingController();
  List<ParsedAccount>? parsed;
  bool saving = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text != null) setState(() => text.text = d!.text!);
  }

  void _read() {
    final r = parseKeep(text.text);
    if (r.isEmpty) {
      toast(context, 'Could not find any account in this text');
      return;
    }
    setState(() => parsed = r);
  }

  Future<void> _saveAll() async {
    final list = parsed!.where((a) => a.include).toList();
    if (list.any((a) => a.product.trim().isEmpty)) {
      toast(context, 'Choose a product for every account');
      return;
    }
    setState(() => saving = true);
    var accounts = 0, members = 0;
    for (final a in list) {
      var info = cfg.product(a.product);
      if (info == null) {
        info = ProductInfo(name: a.product, style: a.style, profiles: a.profiles.length, perProfile: 5);
        cfg.productInfos.add(info);
        await cfg.save();
      }
      final perProfile = a.profiles.isEmpty
          ? 0
          : a.profiles.map((p) => p.members.length).fold<int>(info.perProfile, (x, y) => y > x ? y : x);
      final spots = a.style == 'profiles'
          ? perProfile
          : (a.members.length > info.perProfile ? a.members.length : (info.perProfile < 5 && a.style == 'family' ? 5 : info.perProfile));
      final id = await DB.saveAccount(Account(
        service: a.product,
        plan: a.plan,
        login: a.login,
        password: a.password,
        mailPassword: a.mailPassword,
        expiry: a.end,
        style: a.style,
        status: a.dead ? 'dead' : 'active',
        slotsPerProfile: spots < 1 ? 1 : spots,
      ));
      accounts++;
      Future<void> addMember(ParsedMember m, int? profileId) async {
        final c = await findOrCreateCustomer(m.label, '');
        if (c == null) return;
        await DB.saveSub(Sub(
          customerId: c.id!,
          product: a.product,
          type: 'shared',
          login: m.email,
          quota: m.quota,
          accountId: id,
          profileId: profileId,
          start: today(),
          expiry: m.end ?? DateTime(9999, 12, 31),
          note: m.note,
        ));
        members++;
      }

      for (final p in a.profiles) {
        final pid = await DB.saveProfile(Profile(accountId: id, name: p.name, pin: p.pin));
        for (final m in p.members) {
          await addMember(m, pid);
        }
      }
      for (final m in a.members) {
        await addMember(m, null);
      }
    }
    dataChanged();
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, 'Imported $accounts accounts and $members members');
  }

  @override
  Widget build(BuildContext context) {
    final p = parsed;
    return Scaffold(
      appBar: AppBar(title: Text(p == null ? 'Import from Keep' : 'Check and save')),
      body: p == null ? _input(context) : _preview(context, p),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + MediaQuery.of(context).viewInsets.bottom),
          child: SizedBox(
            height: 50,
            child: p == null
                ? FilledButton(onPressed: _read, child: const Text('Read the note'))
                : FilledButton(
                    onPressed: saving ? null : _saveAll,
                    child: Text('Save ${p.where((a) => a.include).length} accounts'),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _input(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('1. Open your note in Google Keep.\n'
            '2. Select all the text and copy it.\n'
            '3. Paste it here and tap "Read the note".\n'
            'You can check everything before it is saved. Do one note at a time.'),
        const SizedBox(height: 12),
        OutlinedButton.icon(icon: const Icon(Icons.content_paste), label: const Text('Paste'), onPressed: _paste),
        const SizedBox(height: 12),
        TextField(
          controller: text,
          maxLines: 16,
          minLines: 8,
          decoration: const InputDecoration(hintText: 'Paste the note text here', border: OutlineInputBorder()),
        ),
      ],
    );
  }

  Widget _preview(BuildContext context, List<ParsedAccount> list) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text('Check each account. Members without a date get "No end date" – you can set it later. '
              'Some lines may need fixing after saving.'),
        ),
        for (final a in list)
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: a.include,
                    onChanged: (v) => setState(() => a.include = v ?? true),
                    title: Text(a.login.isEmpty ? '(no mail found)' : a.login),
                    subtitle: Text([
                      if (a.plan.isNotEmpty) a.plan,
                      if (a.end != null) 'ends ${fmtDate(a.end)}',
                      a.dead ? 'Dead ❌' : 'Active',
                      if (a.password.isNotEmpty) 'password ✓',
                      if (a.mailPassword.isNotEmpty) 'mail pass ✓',
                    ].join(' · ')),
                  ),
                  ChoiceWrap(
                    options: cfg.products.contains(a.product) || a.product.isEmpty
                        ? cfg.products
                        : [a.product, ...cfg.products],
                    selected: a.product,
                    onSelected: (v) => setState(() => a.product = v),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final e in const {'profiles': 'Profiles', 'family': 'Family', 'login': 'Shared login'}.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: a.style == e.key,
                          onSelected: (_) => setState(() => a.style = e.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final pr in a.profiles)
                    Text('${pr.name}${pr.pin.isEmpty ? '' : ' (PIN ${pr.pin})'}: '
                        '${pr.members.map(_line).join(', ')}'),
                  for (final m in a.members) Text('• ${_line(m)}'),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _line(ParsedMember m) => [
        m.label,
        if (m.quota.isNotEmpty) m.quota,
        if (m.end != null) 'ends ${fmtDate(m.end)}',
        if (m.note.isNotEmpty) '(${m.note})',
      ].join(' ');
}
