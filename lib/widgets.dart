import 'package:flutter/material.dart';

import 'config.dart';
import 'db.dart';
import 'forms.dart';
import 'screens/due_note.dart';
import 'screens/accounts.dart';
import 'screens/customers.dart';
import 'screens/dues.dart';
import 'screens/quick.dart';
import 'screens/settings.dart';
import 'utils.dart';

const Color whatsappGreen = Color(0xFF25D366);

/// Loads data and reloads it whenever [dataVersion] changes.
class DataView<T> extends StatefulWidget {
  const DataView({super.key, required this.load, required this.builder, this.page = false});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final bool page;

  @override
  State<DataView<T>> createState() => _DataViewState<T>();
}

class _DataViewState<T> extends State<DataView<T>> {
  T? _data;
  bool _loaded = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    dataVersion.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget? simple;
    if (_error != null) {
      simple = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Something went wrong:\n$_error', textAlign: TextAlign.center),
        ),
      );
    } else if (!_loaded) {
      simple = const Center(child: CircularProgressIndicator());
    }
    if (simple != null) return widget.page ? Scaffold(appBar: AppBar(), body: simple) : simple;
    return widget.builder(context, _data as T);
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.text, this.color, {super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

StatusChip expiryChip(DateTime d) {
  if (d.year >= 9999) return const StatusChip('No end date', Colors.grey);
  final n = daysLeft(d);
  return StatusChip(expiryText(n), expiryColor(n));
}

StatusChip dueChip(Due d) {
  if (!d.isOpen) return const StatusChip('Fully paid', Colors.green);
  final promised = d.promised;
  if (promised == null) return StatusChip('${money(d.remaining)} due · no date', Colors.orange);
  final n = daysLeft(promised);
  return StatusChip('${money(d.remaining)} · ${dueText(n)}', expiryColor(n));
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.count, this.color});

  final String text;
  final int? count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(
        count == null ? text : '$text ($count)',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: color ?? Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView(this.text, {super.key, this.icon = Icons.inbox_outlined});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    );
  }
}

class ChoiceWrap extends StatelessWidget {
  const ChoiceWrap({super.key, required this.options, required this.selected, required this.onSelected});

  final List<String> options;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final o in options)
          ChoiceChip(label: Text(o), selected: o == selected, onSelected: (_) => onSelected(o)),
      ],
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.allowClear = false,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final d = await pickDate(context, value);
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: allowClear && value != null
              ? IconButton(icon: const Icon(Icons.clear), onPressed: () => onChanged(null))
              : const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(value == null ? 'Not set' : fmtDate(value)),
      ),
    );
  }
}

class PickerTile extends StatelessWidget {
  const PickerTile({super.key, required this.text, required this.icon, this.onTap});

  final String text;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(icon),
        title: Text(text),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

Widget settingsButton(BuildContext context) => IconButton(
      tooltip: 'Settings',
      icon: const Icon(Icons.settings_outlined),
      onPressed: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage())),
    );

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));

void openCustomer(BuildContext context, int id) => push<void>(context, CustomerPage(id: id));

Future<void> showAddMenu(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('What do you want to add?', style: Theme.of(c).textTheme.titleMedium),
            const SizedBox(height: 12),
            _BigChoice(
              icon: Icons.autorenew,
              color: Colors.blue,
              title: 'Renewal note',
              subtitle: 'Who bought what, until when',
              onTap: () {
                Navigator.pop(c);
                push<void>(context, const RenewalNotePage());
              },
            ),
            const SizedBox(height: 10),
            _BigChoice(
              icon: Icons.payments_outlined,
              color: Colors.purple,
              title: 'Due note',
              subtitle: 'Money a customer will pay later',
              onTap: () {
                Navigator.pop(c);
                push<void>(context, const DueNotePage());
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _BigChoice extends StatelessWidget {
  const _BigChoice(
      {required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Renews with the product's usual length, starting from the old end date.
Future<void> quickRenew(BuildContext context, Sub s) async {
  final oldExpiry = s.expiry;
  final wasActive = s.active;
  final base = s.noEnd ? today() : (s.active ? s.expiry : (s.expiry.isAfter(today()) ? s.expiry : today()));
  final label = defaultDurationFor(s);
  final newExpiry = applyDuration(base, label) ?? DateTime(base.year, base.month + 1, base.day);
  await DB.renewSub(s, newExpiry, s.price);
  dataChanged();
  if (!context.mounted) return;
  showUndoSnack(context, SnackBar(
      content: Text('${s.customerName}: renewed until ${fmtDate(newExpiry)} ($label)'),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          s.expiry = oldExpiry;
          s.active = wasActive;
          await DB.saveSub(s);
          dataChanged();
        },
      ),
    ));
}

/// Moves a customer to "Old customers" (not renewing).
Future<void> notRenewing(BuildContext context, Sub s) async {
  await DB.setSubActive(s.id!, false);
  dataChanged();
  if (!context.mounted) return;
  showUndoSnack(context, SnackBar(
      content: Text('${s.customerName} moved to Old customers'),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          await DB.setSubActive(s.id!, true);
          dataChanged();
        },
      ),
    ));
}

/// The usual length for this subscription (product default, or the last period).
String defaultDurationFor(Sub s) {
  for (final d in cfg.durations) {
    if (applyDuration(s.start, d) == s.expiry) return d;
  }
  final p = cfg.product(s.product);
  if (p != null && isValidDuration(p.duration)) return p.duration;
  return '1 month';
}

// ---------- Messages ----------
String _titleCase(String s) => s.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');

/// The lines under the first sentence: package, mails, profile.
String renewDetails(Sub s) {
  final lines = <String>[];
  if (s.detailedMessage) {
    final len = _titleCase(defaultDurationFor(s));
    final mails = s.mails;
    final quotas = mails.map((m) => m.quota).where((q) => q.isNotEmpty).toSet();
    final sameQuota = quotas.length == 1 && mails.every((m) => m.quota.isNotEmpty);
    if (sameQuota && mails.length > 1) {
      lines.add('📦 প্যাকেজ: ${quotas.first} × ${mails.length} Emails · $len');
    } else if (sameQuota) {
      lines.add('📦 প্যাকেজ: ${quotas.first} · $len');
    } else {
      lines.add('📦 প্যাকেজ: $len');
    }
    for (var i = 0; i < mails.length; i++) {
      final label = mails.length == 1 ? 'Mail' : 'Mail ${i + 1}';
      final q = !sameQuota && mails[i].quota.isNotEmpty ? ' (${mails[i].quota})' : '';
      lines.add('📧 $label: ${mails[i].email}$q');
    }
  } else {
    if (s.accountLogin.isNotEmpty) lines.add('📧 Mail: ${s.accountLogin}');
    if (s.profileName.isNotEmpty) lines.add('👤 Profile: ${s.profileName}');
  }
  return lines.join('\n');
}

String _tidy(String text) => text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

/// Builds the renewal message. Same customer + same end date → one combined message.
String buildRenewMessage(List<Sub> subs) {
  final s = subs.first;
  final ended = daysLeft(s.expiry) < 0;
  final when = ended ? 'শেষ হয়েছে' : 'শেষ হবে';
  final name = s.customerName.isNotEmpty && s.customerName != s.mailText ? s.customerName : '';
  if (subs.length == 1) {
    final tpl = s.detailedMessage ? cfg.tplRenew : cfg.tplRenewShared;
    return _tidy(fillTemplate(tpl, {
      'name': name,
      'product': s.product,
      'date': fmtDateLong(s.expiry),
      'when': when,
      'details': renewDetails(s),
      'profile': s.profileName,
      'login': s.accountLogin,
      'price': money(s.price),
    }).replaceAll(', !', '!').replaceAll(' ,', ','));
  }
  final b = StringBuffer()
    ..writeln(name.isEmpty ? 'আসসালামু আলাইকুম!' : 'আসসালামু আলাইকুম, $name!')
    ..writeln()
    ..writeln('আপনার নিচের সাবস্ক্রিপশনগুলোর মেয়াদ ${fmtDateLong(s.expiry)} তারিখে $when:');
  for (final x in subs) {
    b
      ..writeln()
      ..writeln('🔹 ${x.product}')
      ..writeln(renewDetails(x));
  }
  b
    ..writeln()
    ..writeln('রিনিউ করতে চাইলে দয়া করে আমাদের জানাবেন।')
    ..write('ধন্যবাদ ❤️');
  return _tidy(b.toString());
}

Future<void> sendRenewMessage(BuildContext context, Sub s) async {
  var group = [s];
  if (s.active && !s.noEnd) {
    final all = await DB.subs(customerId: s.customerId, active: true);
    group = [
      s,
      for (final x in all)
        if (x.id != s.id && !x.noEnd && daysBetween(x.expiry, s.expiry) == 0) x,
    ];
  }
  if (!context.mounted) return;
  await openWhatsApp(context, s.phone, buildRenewMessage(group));
}

Future<void> sendDueMessage(BuildContext context, Due d) async {
  final subs = await DB.subs(customerId: d.customerId);
  final t = d.title.toLowerCase();
  final mails = <String>[];
  for (final s in subs) {
    if (t.isEmpty || !t.contains(s.product.toLowerCase())) continue;
    for (final m in s.mails) {
      final line = '📧 Mail: ${m.email}${m.quota.isEmpty ? '' : ' (${m.quota})'}';
      if (!mails.contains(line)) mails.add(line);
    }
  }
  if (!context.mounted) return;
  final text = fillTemplate(cfg.tplDue, {
    'name': d.customerName,
    'product': d.title,
    'amount': money(d.remaining),
    'price': money(d.total),
    'date': fmtDate(d.promised),
    'mails': mails.join('\n'),
  });
  await openWhatsApp(context, d.phone, _tidy(text));
}

// ---------- Subscription tile ----------
class SubTile extends StatelessWidget {
  const SubTile(this.s, {super.key, this.showCustomer = true});

  final Sub s;
  final bool showCustomer;

  @override
  Widget build(BuildContext context) {
    final line2 = <String>[
      if (showCustomer) s.product,
      if (s.place.isNotEmpty) s.place,
      if (!s.isPersonal && s.login.isNotEmpty && s.customerName != s.mailText) s.mailText,
      if (s.quota.isNotEmpty) s.quota,
    ].join(' · ');
    final n = daysLeft(s.expiry);
    final needsAction = s.active && !s.noEnd && n <= 0;
    return InkWell(
      onTap: () => showSubDetails(context, s),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(showCustomer ? s.who : s.product,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium),
                      if (line2.isNotEmpty)
                        Text(line2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 4),
                      s.active
                          ? expiryChip(s.expiry)
                          : StatusChip('Old · ended ${fmtDate(s.expiry)}', Colors.grey),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Send renew message',
                  icon: const Icon(Icons.chat, color: whatsappGreen),
                  onPressed: () => sendRenewMessage(context, s),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => _action(context, v),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'details', child: Text('Details')),
                    if (s.active) const PopupMenuItem(value: 'renew', child: Text('Renewed')),
                    if (s.accountId != null) const PopupMenuItem(value: 'login', child: Text('Send login')),
                    PopupMenuItem(value: 'renew_custom', child: Text(s.active ? 'Renew (choose length)' : 'Renew again')),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (s.active) const PopupMenuItem(value: 'stop', child: Text('Not renewing')),
                    if (showCustomer) const PopupMenuItem(value: 'customer', child: Text('Open customer')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            if (needsAction)
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Colors.green),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('Renewed'),
                        onPressed: () => quickRenew(context, s),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Not renewing'),
                        onPressed: () => notRenewing(context, s),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _action(BuildContext context, String v) async {
    switch (v) {
      case 'details':
        await showSubDetails(context, s);
        break;
      case 'renew':
        await quickRenew(context, s);
        break;
      case 'login':
        await sendLoginMessage(context, s);
        break;
      case 'renew_custom':
        await showRenewSheet(context, s);
        break;
      case 'edit':
        await push<void>(context, RenewalNotePage(sub: s));
        break;
      case 'stop':
        await notRenewing(context, s);
        break;
      case 'customer':
        openCustomer(context, s.customerId);
        break;
      case 'delete':
        if (await confirm(context, 'Delete note?',
            'Delete ${s.product} of ${s.customerName}? This cannot be undone.')) {
          await DB.deleteSub(s.id!);
          dataChanged();
        }
        break;
    }
  }
}

// ---------- Due tile ----------
class DueTile extends StatelessWidget {
  const DueTile(this.d, {super.key, this.showCustomer = true});

  final Due d;
  final bool showCustomer;

  @override
  Widget build(BuildContext context) {
    final title = showCustomer ? d.customerName : (d.title.isEmpty ? 'Due' : d.title);
    final what = showCustomer && d.title.isNotEmpty ? '${d.title} · ' : '';
    return ListTile(
      isThreeLine: true,
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${what}Paid ${money(d.paid)} of ${money(d.total)}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          dueChip(d),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (d.isOpen)
            IconButton(
              tooltip: 'Send payment reminder',
              icon: const Icon(Icons.chat, color: whatsappGreen),
              onPressed: () => sendDueMessage(context, d),
            ),
          PopupMenuButton<String>(
            onSelected: (v) => _action(context, v),
            itemBuilder: (_) => [
              if (d.isOpen) const PopupMenuItem(value: 'pay', child: Text('Add payment')),
              const PopupMenuItem(value: 'open', child: Text('Details')),
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              if (showCustomer) const PopupMenuItem(value: 'customer', child: Text('Open customer')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      onTap: () => push<void>(context, DuePage(id: d.id!)),
    );
  }

  Future<void> _action(BuildContext context, String v) async {
    switch (v) {
      case 'pay':
        await showPaymentSheet(context, d);
        break;
      case 'open':
        await push<void>(context, DuePage(id: d.id!));
        break;
      case 'edit':
        await push<void>(context, DueNotePage(due: d));
        break;
      case 'customer':
        openCustomer(context, d.customerId);
        break;
      case 'delete':
        if (await confirm(context, 'Delete due?',
            'Delete this due of ${d.customerName} and its payments?')) {
          await DB.deleteDue(d.id!);
          dataChanged();
        }
        break;
    }
  }
}

// ---------- Account tile ----------
class AccountTile extends StatelessWidget {
  const AccountTile(this.a, {super.key});

  final Account a;

  @override
  Widget build(BuildContext context) {
    final cap = a.capacity;
    final usage = cap > 0 ? '${a.users} of $cap spots used' : '${a.users} users';
    return ListTile(
      leading: CircleAvatar(child: Text(a.service.isEmpty ? '?' : a.service[0].toUpperCase())),
      title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([
            if (a.plan.isNotEmpty) a.plan,
            usage,
            if (a.usesProfiles) '${a.profileCount} profiles',
          ].join(' · ')),
          if (a.isDead) ...[const SizedBox(height: 4), const StatusChip('Dead ❌ – move members', Colors.red)],
          if (a.expiry != null) ...[const SizedBox(height: 4), expiryChip(a.expiry!)],
        ],
      ),
      isThreeLine: a.expiry != null || a.isDead,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => push<void>(context, AccountPage(id: a.id!)),
    );
  }
}

// ---------- Renew sheet ----------
Future<void> showRenewSheet(BuildContext context, Sub s) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => RenewSheet(sub: s),
  );
  if (ok == true && context.mounted) toast(context, 'Renewed');
}

class RenewSheet extends StatefulWidget {
  const RenewSheet({super.key, required this.sub});

  final Sub sub;

  @override
  State<RenewSheet> createState() => _RenewSheetState();
}

class _RenewSheetState extends State<RenewSheet> {
  late bool fromToday;
  String? duration;
  late DateTime newExpiry;
  final amount = TextEditingController();
  bool payLater = false;
  DateTime? promised;
  bool saving = false;

  Sub get s => widget.sub;

  @override
  void initState() {
    super.initState();
    fromToday = s.noEnd || !s.active || daysLeft(s.expiry) < -3;
    duration = defaultDurationFor(s);
    if (!cfg.durations.contains(duration)) duration = null;
    final p = cfg.product(s.product);
    amount.text = numText(p != null && p.price > 0 ? p.price : s.price);
    _recalc();
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  void _recalc() {
    final base = fromToday ? today() : s.expiry;
    final d = duration ?? defaultDurationFor(s);
    newExpiry = applyDuration(base, d) ?? DateTime(base.year, base.month + 1, base.day);
  }

  Future<void> _save() async {
    setState(() => saving = true);
    await DB.renewSub(s, newExpiry, s.price);
    final a = parseNum(amount.text);
    if (payLater && a > 0) {
      await DB.saveDue(Due(
        customerId: s.customerId,
        title: '${s.product} renewal',
        total: a,
        promised: promised,
        created: today(),
      ));
    }
    dataChanged();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Renew ${s.customerName}', style: Theme.of(context).textTheme.titleLarge),
            Text('${s.product} · ended/ends ${fmtDate(s.expiry)}'),
            const FieldLabel('Start the new period from'),
            ChoiceWrap(
              options: const ['Old end date', 'Today'],
              selected: fromToday ? 'Today' : 'Old end date',
              onSelected: (v) => setState(() {
                fromToday = v == 'Today';
                _recalc();
              }),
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
            const SizedBox(height: 14),
            DateField(
              label: 'New end date',
              value: newExpiry,
              onChanged: (d) {
                if (d != null) {
                  setState(() {
                    newExpiry = d;
                    duration = null;
                  });
                }
              },
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: payLater,
              onChanged: (v) => setState(() => payLater = v ?? false),
              title: const Text('Will pay later (add a Due note)'),
            ),
            if (payLater) ...[
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: 'Amount', prefixText: '${cfg.currency} ', border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              PromiseChips(value: promised, onChanged: (d) => setState(() => promised = d)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: saving ? null : _save,
                child: const Text('Save renewal'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quick date chips for "will pay on".
class PromiseChips extends StatelessWidget {
  const PromiseChips({super.key, required this.value, required this.onChanged});

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = today();
    final presets = <String, int>{'Today': 0, 'Tomorrow': 1, 'In 3 days': 3, 'In 7 days': 7};
    final isPreset = value != null && presets.values.contains(daysBetween(t, value!));
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final e in presets.entries)
          ChoiceChip(
            label: Text(e.key),
            selected: value != null && daysBetween(t, value!) == e.value,
            onSelected: (_) => onChanged(DateTime(t.year, t.month, t.day + e.value)),
          ),
        ActionChip(
          avatar: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(value != null && !isPreset ? fmtDate(value) : 'Pick date'),
          onPressed: () async {
            final d = await pickDate(context, value);
            if (d != null) onChanged(d);
          },
        ),
      ],
    );
  }
}

// ---------- Payment sheet ----------
Future<void> showPaymentSheet(BuildContext context, Due d) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => PaymentSheet(due: d),
  );
  if (ok == true && context.mounted) toast(context, 'Payment saved');
}

class PaymentSheet extends StatefulWidget {
  const PaymentSheet({super.key, required this.due});

  final Due due;

  @override
  State<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<PaymentSheet> {
  final amount = TextEditingController();
  String? method;
  DateTime date = today();

  @override
  void initState() {
    super.initState();
    amount.text = numText(widget.due.remaining);
    method = cfg.methods.isNotEmpty ? cfg.methods.first : null;
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final a = parseNum(amount.text);
    if (a <= 0) {
      toast(context, 'Enter an amount');
      return;
    }
    await DB.addPayment(Payment(dueId: widget.due.id!, amount: a, method: method ?? '', date: date));
    dataChanged();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.due;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Payment from ${d.customerName}', style: Theme.of(context).textTheme.titleLarge),
            Text('Still due: ${money(d.remaining)} of ${money(d.total)}'),
            const SizedBox(height: 16),
            TextField(
              controller: amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount received', border: OutlineInputBorder()),
            ),
            const FieldLabel('Paid by'),
            ChoiceWrap(options: cfg.methods, selected: method, onSelected: (v) => setState(() => method = v)),
            const SizedBox(height: 14),
            DateField(label: 'Date', value: date, onChanged: (v) => setState(() => date = v ?? date)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(onPressed: _save, child: const Text('Save payment')),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Pickers ----------
Future<Customer?> pickCustomer(BuildContext context) => showModalBottomSheet<Customer>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CustomerPicker(),
    );

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker();

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  List<Customer> all = [];
  String q = '';

  @override
  void initState() {
    super.initState();
    DB.customers().then((v) {
      if (mounted) setState(() => all = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ql = q.toLowerCase();
    final list = all
        .where((c) => ql.isEmpty || c.name.toLowerCase().contains(ql) || c.phone.contains(ql))
        .toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or number',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.contacts_outlined),
            title: const Text('Pick from phone contacts'),
            onTap: () async {
              final ct = await pickContact(context);
              if (ct == null || !mounted) return;
              final c = await findOrCreateCustomer(ct.name, ct.phone);
              if (!mounted) return;
              Navigator.pop(context, c);
            },
          ),
          ListTile(
            leading: const Icon(Icons.person_add_alt_1),
            title: const Text('New customer (type)'),
            onTap: () async {
              final id = await push<int>(context, CustomerForm(initialName: q));
              if (id == null) return;
              final c = await DB.customer(id);
              if (!mounted) return;
              Navigator.pop(context, c);
            },
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                final c = list[i];
                return ListTile(
                  leading: CircleAvatar(child: Text(c.name.isEmpty ? '?' : c.name[0].toUpperCase())),
                  title: Text(c.name),
                  subtitle: c.phone.isEmpty ? null : Text(c.phone),
                  onTap: () => Navigator.pop(context, c),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Returns the chosen account id, 0 for "no account", or null if cancelled.
Future<int?> pickAccountId(BuildContext context) async {
  final accounts = await DB.accounts();
  if (!context.mounted) return null;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SizedBox(
      height: MediaQuery.of(c).size.height * 0.7,
      child: ListView(
        children: [
          const SectionTitle('Choose shared account'),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('No shared account'),
            onTap: () => Navigator.pop(c, 0),
          ),
          for (final a in accounts)
            ListTile(
              leading: CircleAvatar(child: Text(a.service.isEmpty ? '?' : a.service[0].toUpperCase())),
              title: Text(a.title),
              subtitle: Text(a.capacity > 0 ? '${a.users} of ${a.capacity} spots used' : '${a.users} users'),
              onTap: () => Navigator.pop(c, a.id),
            ),
        ],
      ),
    ),
  );
}


/// Finds a customer by phone number (or exact name), or creates a new one.
Future<Customer?> findOrCreateCustomer(String name, String phone) async {
  final all = await DB.customers();
  final p = normalizePhone(phone);
  for (final c in all) {
    if (p.isNotEmpty && normalizePhone(c.phone) == p) return c;
  }
  final n = name.trim();
  for (final c in all) {
    if (n.isNotEmpty && c.name.toLowerCase() == n.toLowerCase()) {
      if (c.phone.isEmpty && phone.isNotEmpty) {
        c.phone = phone.trim();
        await DB.saveCustomer(c);
      }
      return c;
    }
  }
  final id = await DB.saveCustomer(Customer(name: n.isEmpty ? phone : n, phone: phone.trim()));
  dataChanged();
  return DB.customer(id);
}


/// Shows a snackbar with an Undo button that always closes after 5 seconds.
void showUndoSnack(BuildContext context, SnackBar bar) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  final ctrl = m.showSnackBar(bar);
  Future<void>.delayed(const Duration(seconds: 5), () {
    try {
      ctrl.close();
    } catch (_) {}
  });
}


/// Sends the product's login message (mail, password, profile, PIN, rules) on WhatsApp.
Future<void> sendLoginMessage(BuildContext context, Sub s) async {
  final acc = s.accountId == null ? null : await DB.account(s.accountId!);
  if (!context.mounted) return;
  final info = cfg.product(acc?.service ?? s.product);
  final tpl = info?.loginMessage ?? defaultLoginTpl;
  final text = fillTemplate(tpl, {
    'name': s.customerName.isNotEmpty && s.customerName != s.mailText ? s.customerName : '',
    'product': acc?.service ?? s.product,
    'login': acc?.login ?? '',
    'password': acc?.password ?? '',
    'profile': s.profileName,
    'pin': s.profilePin,
    'email': s.mailText,
    'date': s.noEnd ? '-' : fmtDateLong(s.expiry),
  });
  // Remove lines whose value ended up empty (e.g. "PIN: " for accounts without profiles).
  final clean = text
      .split('\n')
      .where((l) => !RegExp(r'^[^:]{1,20}:\s*$').hasMatch(l.trim()))
      .join('\n')
      .replaceAll(' ,', ',');
  await openWhatsApp(context, s.phone, clean);
}
