import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../forms.dart';
import '../utils.dart';
import '../widgets.dart';

/// One-screen fast entry, like Google Tasks: name, product, type, account, dates, price.
class QuickAddPage extends StatefulWidget {
  const QuickAddPage({super.key});

  @override
  State<QuickAddPage> createState() => _QuickAddPageState();
}

class _QuickAddPageState extends State<QuickAddPage> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final product = TextEditingController();
  final ownLogin = TextEditingController();
  final price = TextEditingController();
  final note = TextEditingController();

  List<Customer> customers = [];
  List<Account> accounts = [];
  Customer? picked;

  String type = 'shared';
  int? accountId;
  List<Profile> profiles = [];
  Map<int, int> profileUsers = {};
  int? profileId;

  DateTime bought = today();
  String? duration;
  late DateTime expiry;

  bool paid = true;
  DateTime? promised;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    duration = cfg.durations.contains('1 month')
        ? '1 month'
        : (cfg.durations.isNotEmpty ? cfg.durations.first : null);
    _recalc();
    DB.customers().then((v) {
      if (mounted) setState(() => customers = v);
    });
    DB.accounts().then((v) {
      if (mounted) setState(() => accounts = v);
    });
  }

  @override
  void dispose() {
    for (final c in [name, phone, product, ownLogin, price, note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _recalc() {
    final d = duration;
    expiry = (d == null ? null : applyDuration(bought, d)) ??
        DateTime(bought.year, bought.month + 1, bought.day);
  }

  List<Customer> get _matches {
    final q = name.text.trim().toLowerCase();
    if (q.isEmpty || picked != null) return const [];
    return customers.where((c) => c.name.toLowerCase().contains(q) || c.phone.contains(q)).take(5).toList();
  }

  List<Account> get _accountsForProduct {
    final p = product.text.trim().toLowerCase();
    if (p.isEmpty) return accounts;
    final same = accounts.where((a) => a.service.toLowerCase() == p).toList();
    return same.isEmpty ? accounts : same;
  }

  Future<void> _selectAccount(int? id) async {
    setState(() {
      accountId = id;
      profileId = null;
      profiles = [];
      profileUsers = {};
    });
    if (id == null) return;
    final ps = await DB.profiles(id);
    final users = await DB.subs(accountId: id, active: true);
    final counts = <int, int>{};
    for (final u in users) {
      final pid = u.profileId;
      if (pid != null) counts[pid] = (counts[pid] ?? 0) + 1;
    }
    if (!mounted || accountId != id) return;
    setState(() {
      profiles = ps;
      profileUsers = counts;
    });
  }

  Future<void> _save({bool another = false}) async {
    final n = name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Write the customer name');
      return;
    }
    if (product.text.trim().isEmpty) {
      toast(context, 'Choose the product');
      return;
    }
    setState(() => saving = true);

    // Find or create the customer.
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
      if (phone.text.trim().isNotEmpty && phone.text.trim() != c.phone) {
        c.phone = phone.text.trim();
        await DB.saveCustomer(c);
      }
    }

    final p = parseNum(price.text);
    final shared = type == 'shared';
    await DB.saveSub(Sub(
      customerId: customerId,
      product: product.text.trim(),
      type: type,
      login: shared ? '' : ownLogin.text.trim(),
      accountId: shared ? accountId : null,
      profileId: shared ? profileId : null,
      start: bought,
      expiry: expiry,
      price: p,
      note: note.text.trim(),
    ));
    if (!paid && p > 0) {
      await DB.saveDue(Due(
        customerId: customerId,
        title: product.text.trim(),
        total: p,
        promised: promised,
        created: today(),
      ));
    }
    dataChanged();
    if (!mounted) return;
    final msg = 'Saved: $n · ${product.text.trim()} until ${fmtDate(expiry)}';
    if (another) {
      toast(context, msg);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const QuickAddPage()));
    } else {
      Navigator.pop(context);
      toast(context, msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    final accs = _accountsForProduct;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quick add'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pushReplacement(
                context, MaterialPageRoute(builder: (_) => const SaleForm())),
            child: const Text('Full form'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          // ---- Customer ----
          TextField(
            controller: name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Customer name',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.person_outline),
              suffixIcon: picked == null
                  ? null
                  : const Tooltip(message: 'Existing customer', child: Icon(Icons.check_circle, color: Colors.green)),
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
              labelText: 'WhatsApp number (optional)',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),

          // ---- Product ----
          const FieldLabel('Product'),
          ChoiceWrap(
            options: cfg.products,
            selected: product.text,
            onSelected: (v) {
              setState(() => product.text = v);
              _selectAccount(null);
            },
          ),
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
          if (type == 'personal') ...[
            const SizedBox(height: 10),
            TextField(
              controller: ownLogin,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Their account email (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ] else ...[
            const FieldLabel('Which shared account'),
            if (accs.isEmpty)
              const Text('No shared account saved yet. You can add it later in the Accounts tab.')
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
                      label: Text('${pr.name} (${profileUsers[pr.id] ?? 0})'),
                      selected: profileId == pr.id,
                      onSelected: (_) => setState(() => profileId = profileId == pr.id ? null : pr.id),
                    ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Number in ( ) = people already in that profile', style: TextStyle(fontSize: 12)),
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
                  _recalc();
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
                    _recalc();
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
            child: ListTile(
              leading: const Icon(Icons.event_available),
              title: Text('Ends on ${fmtDate(expiry)}', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Tap to change'),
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

          // ---- Money ----
          const FieldLabel('Price (optional)'),
          TextField(
            controller: price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              prefixText: '${cfg.currency} ',
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          ChoiceWrap(
            options: const ['Paid', 'Will pay later'],
            selected: paid ? 'Paid' : 'Will pay later',
            onSelected: (v) => setState(() => paid = v == 'Paid'),
          ),
          if (!paid) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final n in const [1, 2, 3, 7])
                  ChoiceChip(
                    label: Text(n == 1 ? 'Tomorrow' : 'In $n days'),
                    selected: promised != null && daysLeft(promised!) == n,
                    onSelected: (_) => setState(() {
                      final t = today();
                      promised = DateTime(t.year, t.month, t.day + n);
                    }),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text(promised == null ? 'Pick date' : fmtDate(promised)),
                  onPressed: () async {
                    final d = await pickDate(context, promised);
                    if (d != null) setState(() => promised = d);
                  },
                ),
              ],
            ),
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
              Expanded(
                child: OutlinedButton(
                  onPressed: saving ? null : () => _save(another: true),
                  child: const Text('Save + next'),
                ),
              ),
              const SizedBox(width: 12),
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
            if (s.isPersonal && s.login.isNotEmpty)
              row(Icons.alternate_email, 'Their account', s.login,
                  trailing: IconButton(
                      icon: const Icon(Icons.copy, size: 20), onPressed: () => copyText(c, s.login, 'Email'))),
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
            if (s.price > 0) row(Icons.payments_outlined, 'Price', money(s.price)),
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
                      showRenewSheet(context, s);
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                    onPressed: () {
                      Navigator.pop(c);
                      push<void>(context, SaleForm(sub: s));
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
