import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../forms.dart';
import '../utils.dart';
import '../widgets.dart';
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
      appBar: AppBar(title: const Text('Accounts')),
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
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'message', child: Text('Message all users')),
                  PopupMenuItem(value: 'renew', child: Text('I renewed this account')),
                  PopupMenuItem(value: 'profile', child: Text('Add profile')),
                  PopupMenuItem(value: 'delete', child: Text('Delete account')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Card(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _info(context, Icons.alternate_email, 'Login', a.login, copy: true),
                      _info(context, Icons.key_outlined, 'Password',
                          showPass ? a.password : (a.password.isEmpty ? '' : '••••••••'),
                          copyValue: a.password,
                          extra: IconButton(
                            icon: Icon(showPass ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => showPass = !showPass),
                          )),
                      if (a.supplier.isNotEmpty) _info(context, Icons.store_outlined, 'Bought from', a.supplier),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.event_outlined),
                        title: const Text('My account expires'),
                        subtitle: Text(a.expiry == null ? 'Not set' : fmtDate(a.expiry)),
                        trailing: a.expiry == null ? null : expiryChip(a.expiry!),
                      ),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.people_outline),
                        title: const Text('Users'),
                        subtitle: Text(a.capacity > 0
                            ? '${d.users.length} of ${a.capacity} spots used · ${a.slotsPerProfile} per profile'
                            : '${d.users.length} users'),
                      ),
                      if (a.note.isNotEmpty)
                        ListTile(dense: true, leading: const Icon(Icons.notes), title: Text(a.note)),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.campaign_outlined),
                  label: const Text('Message all users (e.g. new password)'),
                  onPressed: d.users.isEmpty
                      ? null
                      : () => push<void>(context, BroadcastPage(account: a, users: d.users)),
                ),
              ),
              for (final p in d.profiles)
                _ProfileCard(
                  account: a,
                  profile: p,
                  users: d.users.where((u) => u.profileId == p.id).toList(),
                ),
              if (d.profiles.isEmpty || noProfile.isNotEmpty)
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        title: Text(d.profiles.isEmpty ? 'Users' : 'Not in a profile'),
                        subtitle: Text('${noProfile.length} users'),
                      ),
                      for (final u in noProfile) SubTile(u),
                      if (d.profiles.isEmpty)
                        TextButton.icon(
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Add user'),
                          onPressed: () => push<void>(context, RenewalNotePage(accountId: a.id)),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add profile'),
                  onPressed: () => _editProfile(context, Profile(accountId: a.id!, name: 'Profile ${d.profiles.length + 1}')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _info(BuildContext context, IconData icon, String label, String value,
      {bool copy = false, String? copyValue, Widget? extra}) {
    final toCopy = copyValue ?? (copy ? value : null);
    return ListTile(
      dense: true,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value.isEmpty ? '-' : value),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (extra != null) extra,
          if (toCopy != null && toCopy.isNotEmpty)
            IconButton(
              tooltip: 'Copy',
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () => copyText(context, toCopy, label),
            ),
        ],
      ),
    );
  }

  Future<void> _menu(BuildContext context, String v, Account a, _AccountData d) async {
    switch (v) {
      case 'message':
        if (d.users.isEmpty) {
          toast(context, 'No users in this account');
          return;
        }
        await push<void>(context, BroadcastPage(account: a, users: d.users));
        break;
      case 'renew':
        final base = a.expiry != null && a.expiry!.isAfter(today()) ? a.expiry! : today();
        final picked = await pickDate(context, applyDuration(base, '1 month'));
        if (picked == null) return;
        a.expiry = picked;
        await DB.saveAccount(a);
        dataChanged();
        if (context.mounted) toast(context, 'New expiry: ${fmtDate(picked)}');
        break;
      case 'profile':
        await _editProfile(context, Profile(accountId: a.id!, name: 'Profile ${d.profiles.length + 1}'));
        break;
      case 'delete':
        if (await confirm(context, 'Delete ${a.title}?',
            'The account and its profiles will be deleted. Customers and their subscriptions stay.')) {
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
            decoration: const InputDecoration(labelText: 'Profile PIN (optional)'),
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
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(profile.pin.isEmpty ? profile.name : '${profile.name}  ·  PIN ${profile.pin}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              full ? 'Full · ${users.length} of $slots used' : '${users.length} of $slots used · ${slots - users.length} free',
              style: TextStyle(color: full ? Colors.orange : Colors.green),
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'edit') {
                  await _editProfile(context, profile);
                } else if (v == 'delete') {
                  if (await confirm(context, 'Delete ${profile.name}?',
                      'Users in this profile stay, but will show as "Not in a profile".')) {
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
          ),
          for (final u in users) SubTile(u),
          TextButton.icon(
            icon: const Icon(Icons.person_add_alt_1),
            label: Text('Add user to ${profile.name}'),
            onPressed: () => push<void>(
              context,
              RenewalNotePage(accountId: account.id, profileId: profile.id),
            ),
          ),
        ],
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
      ],
    );
  }
}
