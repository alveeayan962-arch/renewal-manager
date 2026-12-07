import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../forms.dart';
import '../utils.dart';
import '../widgets.dart';
import 'keep_import.dart';
import 'quick.dart';

class _TabData {
  _TabData(this.accounts, this.personal);
  final List<Account> accounts;
  final List<Sub> personal;
}

/// Accounts: shared accounts (with profiles) and personal subscriptions.
class AccountsTab extends StatefulWidget {
  const AccountsTab({super.key});

  @override
  State<AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<AccountsTab> {
  bool personal = false;

  Future<_TabData> _load() async {
    final subs = await DB.subs(active: true);
    return _TabData(await DB.accounts(), subs.where((s) => s.isPersonal).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts'), actions: [
        TextButton.icon(
          icon: const Icon(Icons.content_paste_go),
          label: const Text('Import from Keep'),
          onPressed: () => push<void>(context, const KeepImportPage()),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => personal
            ? push<void>(context, const RenewalNotePage(personal: true))
            : push<void>(context, const AccountForm()),
        icon: const Icon(Icons.add),
        label: Text(personal ? 'Add personal' : 'Add shared account'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.groups_outlined), label: Text('Shared')),
                  ButtonSegment(value: true, icon: Icon(Icons.person_outline), label: Text('Personal')),
                ],
                selected: {personal},
                onSelectionChanged: (v) => setState(() => personal = v.first),
              ),
            ),
          ),
          Expanded(
            child: DataView<_TabData>(
              load: _load,
              builder: (context, d) => personal ? _personalList(context, d.personal) : _sharedList(d.accounts),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sharedList(List<Account> list) {
    if (list.isEmpty) return const _AccountsIntro();
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: list.length,
      itemBuilder: (_, i) => AccountTile(list[i]),
    );
  }

  Widget _personalList(BuildContext context, List<Sub> list) {
    if (list.isEmpty) return const _PersonalIntro();
    // Group by product, soonest end date first inside each group.
    final groups = <String, List<Sub>>{};
    for (final s in list) {
      groups.putIfAbsent(s.product, () => []).add(s);
    }
    final names = groups.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return ListView(
      padding: const EdgeInsets.only(bottom: 90),
      children: [
        for (final n in names) ...[
          SectionTitle(n, count: groups[n]!.length),
          for (final s in groups[n]!) SubTile(s),
        ],
      ],
    );
  }
}

Widget _introLine(BuildContext context, IconData i, String t) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(i, size: 22, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(t, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );

class _PersonalIntro extends StatelessWidget {
  const _PersonalIntro();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
      children: [
        Text('Personal subscriptions', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        _introLine(context, Icons.person_outline,
            'A personal subscription is made on the customer\'s own email (YouTube Premium, Canva, Claude...).'),
        _introLine(context, Icons.alternate_email, 'Save their email, the product and the end date.'),
        _introLine(context, Icons.notifications_active_outlined, 'You get reminded when it ends, like any renewal.'),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add a personal subscription'),
            onPressed: () => push<void>(context, const RenewalNotePage(personal: true)),
          ),
        ),
      ],
    );
  }
}

class _AccountData {
  _AccountData(this.account, this.profiles, this.users);
  final Account? account;
  final List<Profile> profiles;
  final List<Sub> users;
}

/// One account, shown like a Keep note: login details, profiles/members and their end dates.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.id});

  final int id;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  bool showPass = false;

  Future<_AccountData> _load() async => _AccountData(
        await DB.account(widget.id),
        await DB.profiles(widget.id),
        await DB.subs(accountId: widget.id, active: true),
      );

  @override
  Widget build(BuildContext context) {
    return DataView<_AccountData>(
      page: true,
      load: _load,
      builder: (context, d) {
        final a = d.account;
        if (a == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Account not found')));
        }
        final profileIds = d.profiles.map((p) => p.id).toSet();
        final noProfile = d.users.where((u) => !profileIds.contains(u.profileId)).toList();
        return Scaffold(
          appBar: AppBar(
            title: Text(a.service),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => push<void>(context, AccountForm(account: a)),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => _menu(context, v, a, d),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'message', child: Text('Message all members')),
                  const PopupMenuItem(value: 'move', child: Text('Move all members to another account')),
                  const PopupMenuItem(value: 'renew', child: Text('I renewed this account')),
                  PopupMenuItem(value: 'status', child: Text(a.isDead ? 'Mark as working ✅' : 'Mark as dead ❌')),
                  if (a.usesProfiles) const PopupMenuItem(value: 'profile', child: Text('Add profile')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete account')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              _header(context, a, d),
              if (a.isDead)
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  color: Colors.red.withValues(alpha: 0.12),
                  child: ListTile(
                    leading: const Icon(Icons.error_outline, color: Colors.red),
                    title: const Text('This account is dead'),
                    subtitle: Text('${d.users.length} members still here. Move them to a working account.'),
                    trailing: TextButton(onPressed: () => _move(context, a), child: const Text('Move')),
                  ),
                ),
              if (a.usesProfiles) ...[
                for (final p in d.profiles)
                  _ProfileCard(
                    account: a,
                    profile: p,
                    users: d.users.where((u) => u.profileId == p.id).toList(),
                  ),
                if (noProfile.isNotEmpty)
                  _MembersCard(account: a, title: 'Not in a profile', users: noProfile, showEmpty: false),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Add profile'),
                    onPressed: () => _editProfile(
                        context, Profile(accountId: a.id!, name: 'Profile-${d.profiles.length + 1}')),
                  ),
                ),
              ] else
                _MembersCard(
                  account: a,
                  title: a.style == 'family' ? 'Family members' : 'People using this login',
                  users: d.users,
                  showEmpty: true,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, Account a, _AccountData d) {
    Widget row(String label, String value, {String? copy, Widget? extra}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
              Expanded(child: Text(value.isEmpty ? '-' : value, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (extra != null) extra,
              if (copy != null && copy.isNotEmpty)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () => copyText(context, copy, label),
                ),
            ],
          ),
        );
    String hide(String v) => v.isEmpty ? '' : (showPass ? v : '••••••••');
    final used = d.users.length;
    final cap = a.usesProfiles ? d.profiles.length * a.slotsPerProfile : a.slotsPerProfile;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (a.plan.isNotEmpty) Text(a.plan, style: Theme.of(context).textTheme.titleMedium),
                a.isDead ? const StatusChip('Dead ❌', Colors.red) : const StatusChip('Active ✅', Colors.green),
                if (a.expiry != null) expiryChip(a.expiry!),
                StatusChip('$used of $cap used', used >= cap ? Colors.orange : Colors.blueGrey),
              ],
            ),
            const SizedBox(height: 8),
            row('Mail', a.login, copy: a.login),
            row('Password', hide(a.password),
                copy: a.password,
                extra: a.password.isEmpty && a.mailPassword.isEmpty
                    ? null
                    : IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(showPass ? Icons.visibility_off : Icons.visibility, size: 18),
                        onPressed: () => setState(() => showPass = !showPass),
                      )),
            if (a.mailPassword.isNotEmpty) row('Mail pass', hide(a.mailPassword), copy: a.mailPassword),
            if (a.expiry != null) row('Ends on', fmtDate(a.expiry)),
            if (a.supplier.isNotEmpty) row('Bought from', a.supplier),
            if (a.note.isNotEmpty) row('Note', a.note),
          ],
        ),
      ),
    );
  }

  Future<void> _move(BuildContext context, Account a) async {
    final to = await pickAccountId(context);
    if (to == null || to == 0 || to == a.id || !context.mounted) return;
    if (!await confirm(context, 'Move all members?',
        'Everyone keeps their end date. Profile 1 goes to profile 1, and so on.',
        yes: 'Move')) {
      return;
    }
    final n = await DB.moveMembers(a.id!, to);
    dataChanged();
    if (!context.mounted) return;
    toast(context, '$n members moved. Send them the new login.');
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => AccountPage(id: to)));
  }

  Future<void> _menu(BuildContext context, String v, Account a, _AccountData d) async {
    switch (v) {
      case 'message':
        if (d.users.isEmpty) {
          toast(context, 'No members in this account');
          return;
        }
        await push<void>(context, BroadcastPage(account: a, users: d.users));
        break;
      case 'move':
        await _move(context, a);
        break;
      case 'renew':
        final base = a.expiry != null && a.expiry!.isAfter(today()) ? a.expiry! : today();
        final picked = await pickDate(context, applyDuration(base, '1 month'));
        if (picked == null) return;
        a.expiry = picked;
        await DB.saveAccount(a);
        dataChanged();
        if (context.mounted) toast(context, 'New end date: ${fmtDate(picked)}');
        break;
      case 'status':
        a.status = a.isDead ? 'active' : 'dead';
        await DB.saveAccount(a);
        dataChanged();
        break;
      case 'profile':
        await _editProfile(context, Profile(accountId: a.id!, name: 'Profile-${d.profiles.length + 1}'));
        break;
      case 'delete':
        if (await confirm(context, 'Delete ${a.title}?',
            'The account and its profiles will be deleted. Customers and their notes stay.')) {
          await DB.deleteAccount(a.id!);
          dataChanged();
          if (context.mounted) Navigator.pop(context);
        }
        break;
    }
  }
}

Future<void> _editProfile(BuildContext context, Profile p) async {
  final name = TextEditingController(text: p.name);
  final pin = TextEditingController(text: p.pin);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(p.id == null ? 'Add profile' : 'Edit profile'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Profile name')),
          const SizedBox(height: 12),
          TextField(
            controller: pin,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'PIN (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  p.name = name.text.trim();
  p.pin = pin.text.trim();
  await DB.saveProfile(p);
  dataChanged();
}

/// One compact member line, like a line in a Keep note.
class _MemberRow extends StatelessWidget {
  const _MemberRow(this.u, this.account);

  final Sub u;
  final Account account;

  @override
  Widget build(BuildContext context) {
    final sub = <String>[
      if (u.login.isNotEmpty && u.customerName != u.mailText) u.mailText,
      if (u.quota.isNotEmpty) u.quota,
    ].join(' · ');
    return InkWell(
      onTap: () => showMemberSheet(context, account, sub: u),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(u.who, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (sub.isNotEmpty)
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            expiryChip(u.expiry),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'login':
                    await sendLoginMessage(context, u);
                  case 'msg':
                    await sendRenewMessage(context, u);
                  case 'renew':
                    await quickRenew(context, u);
                  case 'stop':
                    await notRenewing(context, u);
                  case 'edit':
                    await showMemberSheet(context, account, sub: u);
                  case 'details':
                    await showSubDetails(context, u);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'login', child: Text('Send login')),
                PopupMenuItem(value: 'msg', child: Text('Send renew message')),
                PopupMenuItem(value: 'renew', child: Text('Renewed')),
                PopupMenuItem(value: 'stop', child: Text('Not renewing')),
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'details', child: Text('Details')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.account, required this.profile, required this.users});

  final Account account;
  final Profile profile;
  final List<Sub> users;

  @override
  Widget build(BuildContext context) {
    final slots = account.slotsPerProfile;
    final full = users.length >= slots;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(
              children: [
                Text(profile.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                if (profile.pin.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text('PIN ${profile.pin}', style: Theme.of(context).textTheme.bodySmall),
                ],
                const Spacer(),
                StatusChip(full ? 'Full $slots/$slots' : '${users.length} of $slots',
                    full ? Colors.orange : Colors.blueGrey),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'edit') {
                      await _editProfile(context, profile);
                    } else if (v == 'delete') {
                      if (await confirm(context, 'Delete ${profile.name}?',
                          'Members in this profile stay, under "Not in a profile".')) {
                        await DB.deleteProfile(profile.id!);
                        dataChanged();
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Rename / PIN')),
                    PopupMenuItem(value: 'delete', child: Text('Delete profile')),
                  ],
                ),
              ],
            ),
          ),
          for (final u in users) _MemberRow(u, account),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              label: Text('Add to ${profile.name}'),
              onPressed: () => showMemberSheet(context, account, profile: profile),
            ),
          ),
        ],
      ),
    );
  }
}

/// Members of a family / shared-login account, with empty spots shown.
class _MembersCard extends StatelessWidget {
  const _MembersCard({required this.account, required this.title, required this.users, required this.showEmpty});

  final Account account;
  final String title;
  final List<Sub> users;
  final bool showEmpty;

  @override
  Widget build(BuildContext context) {
    final empty = showEmpty ? (account.slotsPerProfile - users.length).clamp(0, 50).toInt() : 0;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Spacer(),
                if (showEmpty) StatusChip('${users.length} of ${account.slotsPerProfile}', Colors.blueGrey),
              ],
            ),
          ),
          for (final u in users) _MemberRow(u, account),
          for (var i = 0; i < empty; i++)
            ListTile(
              dense: true,
              title: Text('Empty spot ${users.length + i + 1}',
                  style: TextStyle(color: Theme.of(context).colorScheme.outline)),
              trailing: TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add'),
                onPressed: () => showMemberSheet(context, account),
              ),
            ),
          if (empty == 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add member'),
                onPressed: () => showMemberSheet(context, account),
              ),
            ),
        ],
      ),
    );
  }
}

/// Quick add / edit of one member, right from the account card.
Future<void> showMemberSheet(BuildContext context, Account account, {Profile? profile, Sub? sub}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MemberSheet(account: account, profile: profile, sub: sub),
  );
}

class _MemberSheet extends StatefulWidget {
  const _MemberSheet({required this.account, this.profile, this.sub});

  final Account account;
  final Profile? profile;
  final Sub? sub;

  @override
  State<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<_MemberSheet> {
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final quota = TextEditingController();
  String? duration;
  late DateTime start;
  DateTime? expiry; // null = no end date
  bool saving = false;

  bool get isEdit => widget.sub != null;
  bool get family => widget.account.style == 'family';
  bool get storage => cfg.product(widget.account.service)?.hasStorage ?? false;

  @override
  void initState() {
    super.initState();
    final s = widget.sub;
    if (s != null) {
      name.text = s.customerName == s.mailText ? '' : s.customerName;
      email.text = s.mails.isEmpty ? '' : s.mails.first.email;
      if (s.mails.isNotEmpty && s.mails.first.quota.isNotEmpty) quota.text = s.mails.first.quota;
      phone.text = s.phone;
      quota.text = s.quota;
      start = s.start;
      expiry = s.noEnd ? null : s.expiry;
    } else {
      start = today();
      final info = cfg.product(widget.account.service);
      duration = info != null && cfg.durations.contains(info.duration)
          ? info.duration
          : (cfg.durations.contains('1 month') ? '1 month' : null);
      final d = duration;
      expiry = d == null ? null : applyDuration(start, d);
    }
  }

  @override
  void dispose() {
    for (final c in [name, email, phone, quota]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _contacts() async {
    final ct = await pickContact(context);
    if (ct == null) return;
    setState(() {
      name.text = ct.name;
      phone.text = ct.phone;
    });
  }

  Future<void> _save({bool sendLogin = false}) async {
    final n = name.text.trim();
    final e = email.text.trim();
    if (n.isEmpty && e.isEmpty) {
      toast(context, 'Write a name or an email');
      return;
    }
    setState(() => saving = true);
    final old = widget.sub;
    int customerId;
    if (old != null) {
      customerId = old.customerId;
      final c = await DB.customer(customerId);
      if (c != null) {
        c.name = n.isNotEmpty ? n : e;
        c.phone = phone.text.trim();
        await DB.saveCustomer(c);
      }
    } else {
      final c = await findOrCreateCustomer(n.isNotEmpty ? n : e, phone.text.trim());
      customerId = c!.id!;
    }
    final id = await DB.saveSub(Sub(
      id: old?.id,
      customerId: customerId,
      product: widget.account.service,
      type: 'shared',
      login: e,
      quota: quota.text.trim(),
      accountId: widget.account.id,
      profileId: old?.profileId ?? widget.profile?.id,
      start: start,
      expiry: expiry ?? DateTime(9999, 12, 31),
      price: old?.price ?? 0,
      cost: old?.cost ?? 0,
      active: old?.active ?? true,
      note: old?.note ?? '',
    ));
    dataChanged();
    if (sendLogin) {
      final subs = await DB.subs(accountId: widget.account.id);
      for (final s in subs) {
        if (s.id == id && mounted) await sendLoginMessage(context, s);
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final where = widget.profile?.name ?? (widget.sub?.profileName.isNotEmpty == true ? widget.sub!.profileName : widget.account.service);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(isEdit ? 'Edit member' : 'Add to $where', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.contacts_outlined),
              label: const Text('Pick from phone contacts'),
              onPressed: _contacts,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder(), isDense: true),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: family ? 'Their email (for family invite)' : 'Their email (optional)',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'WhatsApp number (optional)', border: OutlineInputBorder(), isDense: true),
            ),
            if (storage) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final q in const ['50 GB', '100 GB', '200 GB', '500 GB', '1 TB', '2 TB'])
                    ChoiceChip(
                      label: Text(q),
                      selected: quota.text == q,
                      onSelected: (_) => setState(() => quota.text = quota.text == q ? '' : q),
                    ),
                ],
              ),
            ],
            const FieldLabel('How long'),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final d in cfg.durations)
                  ChoiceChip(
                    label: Text(d),
                    selected: duration == d,
                    onSelected: (_) => setState(() {
                      duration = d;
                      expiry = applyDuration(isEdit ? today() : start, d);
                    }),
                  ),
                ChoiceChip(
                  label: const Text('No end date'),
                  selected: expiry == null,
                  onSelected: (_) => setState(() {
                    expiry = null;
                    duration = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_available),
              title: Text(expiry == null ? 'No end date (no reminder)' : 'Ends on ${fmtDate(expiry)}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Tap to pick a date'),
              onTap: () async {
                final d = await pickDate(context, expiry);
                if (d != null) {
                  setState(() {
                    expiry = d;
                    duration = null;
                  });
                }
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: saving ? null : () => _save(), child: const Text('Save')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.send, size: 18),
                    label: const Text('Save + send login'),
                    onPressed: saving ? null : () => _save(sendLogin: true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Send the same update (e.g. new password) to every user, one by one.
class BroadcastPage extends StatefulWidget {
  const BroadcastPage({super.key, required this.account, required this.users});

  final Account account;
  final List<Sub> users;

  @override
  State<BroadcastPage> createState() => _BroadcastPageState();
}

class _BroadcastPageState extends State<BroadcastPage> {
  final tpl = TextEditingController(text: cfg.tplAccount);
  final sent = <int>{};

  @override
  void dispose() {
    tpl.dispose();
    super.dispose();
  }

  String _text(Sub u) => fillTemplate(tpl.text, {
        'name': u.customerName,
        'product': widget.account.service,
        'login': widget.account.login,
        'password': widget.account.password,
        'profile': u.profileName,
        'date': fmtDate(u.expiry),
        'price': money(u.price),
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Message ${widget.account.service} users')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Tap Send for each person. WhatsApp opens with the message ready – '
              'just press Send there, then come back.'),
          const SizedBox(height: 12),
          TextField(
            controller: tpl,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Message',
              helperText: 'You can use {name} {product} {login} {password} {profile} {date}',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Text('${sent.length} of ${widget.users.length} sent',
              style: Theme.of(context).textTheme.titleSmall),
          for (final u in widget.users)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                sent.contains(u.id) ? Icons.check_circle : Icons.radio_button_unchecked,
                color: sent.contains(u.id) ? Colors.green : null,
              ),
              title: Text(u.customerName),
              subtitle: Text([u.profileName, u.phone].where((e) => e.isNotEmpty).join(' · ')),
              trailing: FilledButton.tonal(
                onPressed: () async {
                  await openWhatsApp(context, u.phone, _text(u));
                  setState(() => sent.add(u.id!));
                },
                child: Text(sent.contains(u.id) ? 'Again' : 'Send'),
              ),
            ),
        ],
      ),
    );
  }
}


class _AccountsIntro extends StatelessWidget {
  const _AccountsIntro();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
      children: [
        Text('Shared accounts', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        _introLine(context, Icons.groups_outlined,
            'A shared account is one Netflix, Prime, ChatGPT... account that you sell to many customers.'),
        _introLine(context, Icons.key_outlined, 'Save its email, password and the date YOUR account ends.'),
        _introLine(context, Icons.people_outline, 'See every profile and who is in it, with each customer\'s end date.'),
        _introLine(context, Icons.notifications_active_outlined, 'You get reminded before your account ends.'),
        _introLine(context, Icons.person_outline, 'Sold on the customer\'s own email? Use the Personal tab above.'),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add my first shared account'),
            onPressed: () => push<void>(context, const AccountForm()),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.content_paste_go),
            label: const Text('Import from Google Keep'),
            onPressed: () => push<void>(context, const KeepImportPage()),
          ),
        ),
      ],
    );
  }
}
