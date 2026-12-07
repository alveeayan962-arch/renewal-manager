import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../utils.dart';
import '../widgets.dart';

/// Renewal note: who bought what, until when. No price.
/// Used for new notes and for editing.
class RenewalNotePage extends StatefulWidget {
  const RenewalNotePage({super.key, this.sub, this.customer, this.accountId, this.profileId, this.personal = false});

  final Sub? sub;
  final bool personal;
  final Customer? customer;
  final int? accountId;
  final int? profileId;

  @override
  State<RenewalNotePage> createState() => _RenewalNotePageState();
}

class _RenewalNotePageState extends State<RenewalNotePage> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final product = TextEditingController();
  final List<({TextEditingController email, String quota})> mailRows = [];
  final amount = TextEditingController();
  final note = TextEditingController();

  List<Customer> customers = [];
  List<Account> accounts = [];
  Customer? picked;

  String type = 'shared';
  int? accountId;
  List<Profile> profiles = [];
  Map<int, int> profileUsers = {};
  int? profileId;
  int perProfile = 2;

  DateTime bought = today();
  String? duration;
  late DateTime expiry;

  bool payLater = false;
  DateTime? promised;
  bool saving = false;

  bool get isEdit => widget.sub != null;

  @override
  void initState() {
    super.initState();
    final s = widget.sub;
    if (s != null) {
      name.text = s.customerName;
      phone.text = s.phone;
      product.text = s.product;
      type = s.type;
      for (final m in s.mails) {
        mailRows.add((email: TextEditingController(text: m.email), quota: m.quota));
      }
      note.text = s.note;
      bought = s.start;
      expiry = s.expiry;
      accountId = s.accountId;
      profileId = s.profileId;
      duration = null;
      for (final d in cfg.durations) {
        if (applyDuration(bought, d) == expiry) duration = d;
      }
    } else {
      final c = widget.customer;
      if (c != null) {
        picked = c;
        name.text = c.name;
        phone.text = c.phone;
      }
      accountId = widget.accountId;
      if (widget.personal) type = 'personal';
      profileId = widget.profileId;
      duration = cfg.durations.contains('1 month')
          ? '1 month'
          : (cfg.durations.isNotEmpty ? cfg.durations.first : null);
      _recalc();
    }
    DB.customers().then((v) {
      if (!mounted) return;
      setState(() {
        customers = v;
        if (widget.sub != null) {
          for (final c in v) {
            if (c.id == widget.sub!.customerId) picked = c;
          }
        }
      });
    });
    DB.accounts().then((v) {
      if (!mounted) return;
      setState(() => accounts = v);
      final a = accountId;
      if (a != null) {
        for (final x in v) {
          if (x.id == a && product.text.isEmpty) {
            setState(() => product.text = x.service);
            _applyProduct(x.service, keepAccount: true);
          }
        }
        _selectAccount(a, keepProfile: true);
      }
    });
  }

  @override
  void dispose() {
    for (final r in mailRows) {
      r.email.dispose();
    }
    for (final c in [name, phone, product, amount, note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _recalc() {
    final d = duration;
    expiry = (d == null ? null : applyDuration(bought, d)) ??
        DateTime(bought.year, bought.month + 1, bought.day);
  }

  void _applyProduct(String v, {bool keepAccount = false}) {
    final info = cfg.product(v);
    setState(() {
      product.text = v;
      if (info != null) {
        if (!widget.personal) type = info.type;
        if (cfg.durations.contains(info.duration)) {
          duration = info.duration;
          _recalc();
        }
        if (info.price > 0) amount.text = numText(info.price);
        if (mailRows.isEmpty && (info.type == 'personal' || info.hasStorage)) {
          mailRows.add((email: TextEditingController(), quota: info.hasStorage ? '100 GB' : ''));
        }
        perProfile = info.perProfile;
      }
    });
    if (!keepAccount) {
      // Pick the only matching account automatically.
      final same = accounts.where((a) => a.service.toLowerCase() == v.toLowerCase()).toList();
      _selectAccount(same.length == 1 ? same.first.id : null);
    }
  }

  List<Customer> get _matches {
    final q = name.text.trim().toLowerCase();
    if (q.isEmpty || picked != null) return const [];
    return customers
        .where((c) => c.name.toLowerCase().contains(q) || c.phone.contains(q))
        .take(5)
        .toList();
  }

  List<Account> get _accountsForProduct {
    final p = product.text.trim().toLowerCase();
    if (p.isEmpty) return accounts;
    final same = accounts.where((a) => a.service.toLowerCase() == p).toList();
    return same.isEmpty ? accounts : same;
  }

  Future<void> _selectAccount(int? id, {bool keepProfile = false}) async {
    setState(() {
      accountId = id;
      if (!keepProfile) profileId = null;
      profiles = [];
      profileUsers = {};
    });
    if (id == null) return;
    final ps = await DB.profiles(id);
    final users = await DB.subs(accountId: id, active: true);
    final counts = <int, int>{};
    for (final u in users) {
      if (u.id == widget.sub?.id) continue;
      final pid = u.profileId;
      if (pid != null) counts[pid] = (counts[pid] ?? 0) + 1;
    }
    Account? acc;
    for (final a in accounts) {
      if (a.id == id) acc = a;
    }
    if (!mounted || accountId != id) return;
    setState(() {
      profiles = ps;
      profileUsers = counts;
      if (acc != null) perProfile = acc.slotsPerProfile;
      // Suggest the first profile with a free spot.
      if (profileId == null) {
        for (final p in ps) {
          if ((counts[p.id] ?? 0) < perProfile) {
            profileId = p.id;
            break;
          }
        }
      }
    });
  }

  Future<void> _fromContacts() async {
    final ct = await pickContact(context);
    if (ct == null) return;
    Customer? match;
    final p = normalizePhone(ct.phone);
    for (final c in customers) {
      if (p.isNotEmpty && normalizePhone(c.phone) == p) match = c;
    }
    setState(() {
      picked = match;
      name.text = match?.name ?? ct.name;
      phone.text = match?.phone ?? ct.phone;
    });
  }

  Future<void> _save({bool another = false}) async {
    final n = name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Write or pick the customer name');
      return;
    }
    if (product.text.trim().isEmpty) {
      toast(context, 'Choose the product');
      return;
    }
    setState(() => saving = true);

    var c = picked;
    if (c == null) {
      for (final x in customers) {
        if (x.name.toLowerCase() == n.toLowerCase()) {
          c = x;
          break;
        }
      }
    }
    int customerId;
    if (c == null) {
      customerId = await DB.saveCustomer(Customer(name: n, phone: phone.text.trim()));
    } else {
      customerId = c.id!;
      final ph = phone.text.trim();
      if (ph != c.phone || n != c.name) {
        c.phone = ph;
        c.name = n;
        await DB.saveCustomer(c);
      }
    }

    final shared = type == 'shared';
    final old = widget.sub;
    await DB.saveSub(Sub(
      id: old?.id,
      customerId: customerId,
      product: product.text.trim(),
      type: type,
      login: [
        for (final r in mailRows)
          if (r.email.text.trim().isNotEmpty) r.quota.isEmpty ? r.email.text.trim() : '${r.email.text.trim()}|${r.quota}',
      ].join('\n'),
      quota: '',
      accountId: shared ? accountId : null,
      profileId: shared ? profileId : null,
      start: bought,
      expiry: expiry,
      price: old?.price ?? 0,
      cost: old?.cost ?? 0,
      active: old?.active ?? true,
      note: note.text.trim(),
    ));
    final a = parseNum(amount.text);
    if (!isEdit && payLater && a > 0) {
      await DB.saveDue(Due(
        customerId: customerId,
        title: product.text.trim(),
        total: a,
        promised: promised,
        created: today(),
      ));
    }
    dataChanged();
    if (!mounted) return;
    final msg = 'Saved: $n · ${product.text.trim()} until ${fmtDate(expiry)}';
    if (another) {
      toast(context, msg);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RenewalNotePage()));
    } else {
      Navigator.pop(context);
      toast(context, msg);
    }
  }

  bool get _storage => cfg.product(product.text)?.hasStorage ?? false;

  Widget _mailRow(int i) {
    final r = mailRows[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: r.email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: mailRows.length == 1 ? 'Mail' : 'Mail ${i + 1}',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  mailRows.removeAt(i).email.dispose();
                }),
              ),
            ],
          ),
          if (_storage)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final q in const ['50 GB', '100 GB', '200 GB', '500 GB', '1 TB', '2 TB'])
                    ChoiceChip(
                      label: Text(q),
                      selected: r.quota == q,
                      onSelected: (_) => setState(() {
                        mailRows[i] = (email: r.email, quota: r.quota == q ? '' : q);
                      }),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    final accs = _accountsForProduct;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit renewal note' : 'Renewal note')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          // ---- Customer ----
          const FieldLabel('Customer'),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.contacts_outlined),
              label: const Text('Pick from phone contacts'),
              onPressed: _fromContacts,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name (or type it)',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.person_outline),
              suffixIcon: picked == null
                  ? null
                  : const Tooltip(
                      message: 'Saved customer', child: Icon(Icons.check_circle, color: Colors.green)),
            ),
            onChanged: (_) => setState(() => picked = null),
          ),
          if (matches.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final c in matches)
                    ActionChip(
                      avatar: const Icon(Icons.person, size: 18),
                      label: Text(c.phone.isEmpty ? c.name : '${c.name} · ${c.phone}'),
                      onPressed: () => setState(() {
                        picked = c;
                        name.text = c.name;
                        phone.text = c.phone;
                      }),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'WhatsApp number',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),

          // ---- Product ----
          const FieldLabel('Product'),
          ChoiceWrap(options: cfg.products, selected: product.text, onSelected: (v) => _applyProduct(v)),
          const SizedBox(height: 8),
          TextField(
            controller: product,
            decoration: const InputDecoration(
              hintText: 'Or type another product',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),

          // ---- Type ----
          const FieldLabel('Type'),
          ChoiceWrap(
            options: const ['Shared', 'Personal'],
            selected: type == 'personal' ? 'Personal' : 'Shared',
            onSelected: (v) => setState(() => type = v.toLowerCase()),
          ),
          const FieldLabel('Customer mails (optional)'),
          for (var i = 0; i < mailRows.length; i++) _mailRow(i),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              label: Text(mailRows.isEmpty ? 'Add mail' : 'Add another mail'),
              onPressed: () => setState(() {
                final last = mailRows.isEmpty ? '' : mailRows.last.quota;
                mailRows.add((email: TextEditingController(), quota: last));
              }),
            ),
          ),
          if (type != 'personal') ...[
            const FieldLabel('Which account'),
            if (accs.isEmpty)
              const Text('No shared account saved yet. Add it in the Accounts tab.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final a in accs)
                    ChoiceChip(
                      label: Text(a.login.isEmpty ? a.service : '${a.service} · ${a.login}'),
                      selected: accountId == a.id,
                      onSelected: (_) => _selectAccount(accountId == a.id ? null : a.id),
                    ),
                ],
              ),
            if (profiles.isNotEmpty) ...[
              const FieldLabel('Profile'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final pr in profiles)
                    ChoiceChip(
                      label: Text(
                          '${pr.name}  ${profileUsers[pr.id] ?? 0}/$perProfile${(profileUsers[pr.id] ?? 0) >= perProfile ? ' full' : ''}'),
                      selected: profileId == pr.id,
                      onSelected: (_) => setState(() => profileId = profileId == pr.id ? null : pr.id),
                    ),
                ],
              ),
            ],
          ],

          // ---- Dates ----
          const FieldLabel('Bought on'),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Today'),
                selected: bought == today(),
                onSelected: (_) => setState(() {
                  bought = today();
                  if (duration != null) _recalc();
                }),
              ),
              ActionChip(
                avatar: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(bought == today() ? 'Other date' : fmtDate(bought)),
                onPressed: () async {
                  final d = await pickDate(context, bought);
                  if (d == null) return;
                  setState(() {
                    bought = d;
                    if (duration != null) _recalc();
                  });
                },
              ),
            ],
          ),
          const FieldLabel('How long'),
          ChoiceWrap(
            options: cfg.durations,
            selected: duration,
            onSelected: (v) => setState(() {
              duration = v;
              _recalc();
            }),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              leading: const Icon(Icons.event_available),
              title: Text('Ends on ${fmtDate(expiry)}', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('You get a reminder on this day. Tap to change.'),
              onTap: () async {
                final d = await pickDate(context, expiry);
                if (d == null) return;
                setState(() {
                  expiry = d;
                  duration = null;
                });
              },
            ),
          ),

          // ---- Pay later ----
          if (!isEdit) ...[
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: payLater,
              onChanged: (v) => setState(() => payLater = v ?? false),
              title: const Text('Will pay later'),
              subtitle: const Text('Also adds a Due note'),
            ),
            if (payLater) ...[
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: '${cfg.currency} ',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              PromiseChips(value: promised, onChanged: (d) => setState(() => promised = d)),
            ],
          ],

          const FieldLabel('Note (optional)'),
          TextField(
            controller: note,
            maxLines: 2,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + MediaQuery.of(context).viewInsets.bottom),
          child: Row(
            children: [
              if (!isEdit) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: saving ? null : () => _save(another: true),
                    child: const Text('Save + next'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 50,
                  child: FilledButton(
                    onPressed: saving ? null : () => _save(),
                    child: const Text('Save'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows everything about one subscription.
Future<void> showSubDetails(BuildContext context, Sub s) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) {
      Widget row(IconData icon, String label, String value, {Widget? trailing}) => ListTile(
            dense: true,
            leading: Icon(icon),
            title: Text(label),
            subtitle: Text(value.isEmpty ? '-' : value, style: const TextStyle(fontSize: 15)),
            trailing: trailing,
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(s.customerName, style: Theme.of(c).textTheme.titleLarge),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: s.active ? expiryChip(s.expiry) : StatusChip('Stopped', Colors.grey),
                ),
              ),
            ),
            row(Icons.shopping_bag_outlined, 'Product', s.product),
            row(Icons.category_outlined, 'Type', s.isPersonal ? 'Personal' : 'Shared'),
            for (final m in s.mails)
              row(Icons.alternate_email, m.quota.isEmpty ? 'Their mail' : 'Their mail · ${m.quota}', m.email,
                  trailing: IconButton(
                      icon: const Icon(Icons.copy, size: 20), onPressed: () => copyText(c, m.email, 'Email'))),
            if (!s.isPersonal)
              row(Icons.manage_accounts_outlined, 'Shared account',
                  s.accountId == null ? 'Not chosen' : (s.accountLogin.isEmpty ? s.accountService : s.accountLogin),
                  trailing: s.accountLogin.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.copy, size: 20),
                          onPressed: () => copyText(c, s.accountLogin, 'Login'))),
            if (!s.isPersonal && s.accountPassword.isNotEmpty)
              row(Icons.key_outlined, 'Password', '••••••••',
                  trailing: IconButton(
                      icon: const Icon(Icons.copy, size: 20),
                      onPressed: () => copyText(c, s.accountPassword, 'Password'))),
            if (!s.isPersonal && s.profileName.isNotEmpty) row(Icons.person_pin_outlined, 'Profile', s.profileName),
            row(Icons.shopping_cart_outlined, 'Bought on', fmtDate(s.start)),
            row(Icons.event_outlined, 'Ends on', fmtDate(s.expiry)),
            if (s.phone.isNotEmpty) row(Icons.phone_outlined, 'WhatsApp', s.phone),
            if (s.note.isNotEmpty) row(Icons.notes, 'Note', s.note),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: whatsappGreen),
                    icon: const Icon(Icons.chat),
                    label: const Text('Message'),
                    onPressed: () => sendRenewMessage(c, s),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.autorenew),
                    label: Text(s.active ? 'Renewed' : 'Renew again'),
                    onPressed: () {
                      Navigator.pop(c);
                      if (s.active) {
                        quickRenew(context, s);
                      } else {
                        showRenewSheet(context, s);
                      }
                    },
                  ),
                  if (s.active)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.close),
                      label: const Text('Not renewing'),
                      onPressed: () {
                        Navigator.pop(c);
                        notRenewing(context, s);
                      },
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                    onPressed: () {
                      Navigator.pop(c);
                      push<void>(context, RenewalNotePage(sub: s));
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.person_outline),
                    label: const Text('Customer'),
                    onPressed: () {
                      Navigator.pop(c);
                      openCustomer(context, s.customerId);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
