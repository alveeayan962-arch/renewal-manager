import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../cloud.dart';
import '../config.dart';
import '../db.dart';
import '../notify.dart';
import '../utils.dart';
import '../widgets.dart';
import 'help.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Future<void> _saved() async {
    await cfg.save();
    dataChanged();
    if (mounted) setState(() {});
  }

  Future<void> _pickTime(int h, int m, void Function(int h, int m) set) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: h, minute: m));
    if (t == null) return;
    set(t.hour, t.minute);
    await _saved();
  }

  Future<void> _askNumber(String title, int current, String hint, void Function(int v) set) async {
    final r = await askText(context, title, initial: '$current', hint: hint, number: true);
    if (r == null) return;
    final v = int.tryParse(r.trim());
    if (v == null || v < 0 || v > 365) {
      if (mounted) toast(context, 'Please write a number');
      return;
    }
    set(v);
    await _saved();
  }

  @override
  Widget build(BuildContext context) {
    final days = [...cfg.reminderDays]..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('How to use this app'),
            subtitle: const Text('Simple step-by-step guide'),
            onTap: () => push<void>(context, const HelpPage()),
          ),
          const SectionTitle('Google backup'),
          const GoogleBackupCard(),
          const SectionTitle('Look'),
          ListTile(
            leading: const Icon(Icons.dark_mode_outlined),
            title: const Text('Theme'),
            subtitle: Text(const {'system': 'Same as phone', 'light': 'Light', 'dark': 'Dark'}[cfg.themeMode] ??
                'Same as phone'),
            onTap: _pickTheme,
          ),
          const SectionTitle('Daily reminder'),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Once a day you get one notification with everyone to renew and every payment to '
                'collect, then one alarm. Opening the app stops the alarm.'),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Daily notification'),
            value: cfg.notifOn,
            onChanged: (v) {
              cfg.notifOn = v;
              _saved();
            },
          ),
          if (cfg.notifOn) ...[
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Notification time'),
              subtitle: Text(fmtTime(cfg.notifHour, cfg.notifMinute)),
              onTap: () => _pickTime(cfg.notifHour, cfg.notifMinute, (h, m) {
                cfg.notifHour = h;
                cfg.notifMinute = m;
              }),
            ),
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Notification sound'),
              subtitle: Text(soundNames[cfg.notifSound] ?? cfg.notifSound),
              onTap: () async {
                await push<void>(context, const SoundPage(alarm: false));
                if (mounted) setState(() {});
              },
            ),
          ],
          SwitchListTile(
            secondary: const Icon(Icons.alarm),
            title: const Text('Daily alarm'),
            subtitle: const Text('Rings until you open the app or tap Stop'),
            value: cfg.alarmOn,
            onChanged: (v) {
              cfg.alarmOn = v;
              _saved();
            },
          ),
          if (cfg.alarmOn) ...[
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Alarm time'),
              subtitle: Text('${fmtTime(cfg.alarmHour, cfg.alarmMinute)}'
                  '${cfg.notifOn ? '  ·  skipped if you already opened the app after the notification' : ''}'),
              onTap: () => _pickTime(cfg.alarmHour, cfg.alarmMinute, (h, m) {
                cfg.alarmHour = h;
                cfg.alarmMinute = m;
              }),
            ),
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Alarm sound'),
              subtitle: Text(soundNames[cfg.alarmSound] ?? cfg.alarmSound),
              onTap: () async {
                await push<void>(context, const SoundPage(alarm: true));
                if (mounted) setState(() {});
              },
            ),
          ],
          ListTile(
            leading: const Icon(Icons.event_repeat),
            title: const Text('Tell me before the end date'),
            subtitle: Text(days.isEmpty
                ? 'Only after it ends'
                : days.map((d) => d == 0 ? 'on the day' : '$d day${d == 1 ? '' : 's'} before').join(', ')),
            onTap: _pickDays,
          ),
          ListTile(
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('My account reminder'),
            subtitle: Text('${cfg.accountRemindDays} days before my shared account ends'),
            onTap: () => _askNumber('Days before my account ends', cfg.accountRemindDays, 'e.g. 3',
                (v) => cfg.accountRemindDays = v),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Extra days and late payments'),
            subtitle: Text('Customers using extra days and late payments are in the reminder every day until you act.'),
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Test in 1 minute'),
            subtitle: const Text('Tap, then close the app and lock the phone'),
            onTap: () async {
              await Notifier.askPermissions();
              await Notifier.testIn(const Duration(minutes: 1));
              if (context.mounted) toast(context, 'Test set. Close the app and lock the phone.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.phonelink_setup),
            title: const Text('Phone setup guide'),
            subtitle: const Text('Do this once so the alarm always rings (Vivo etc.)'),
            onTap: () => push<void>(context, const SetupGuidePage()),
          ),
          const SectionTitle('Products & lists'),
          ListTile(
            leading: const Icon(Icons.shopping_bag_outlined),
            title: const Text('Products'),
            subtitle: Text(cfg.products.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () async {
              await push<void>(context, const ProductsPage());
              if (mounted) setState(() {});
            },
          ),
          _listTile('Durations', Icons.timelapse, cfg.durations, (v) => cfg.durations = v,
              help: 'Write like: 7 days, 2 weeks, 1 month, 3 months, 1 year', validate: isValidDuration),
          _listTile('Payment methods', Icons.account_balance_wallet_outlined, cfg.methods,
              (v) => cfg.methods = v),
          _listTile('Customer tags', Icons.label_outline, cfg.tags, (v) => cfg.tags = v),
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: const Text('Currency sign'),
            subtitle: Text(cfg.currency),
            onTap: () async {
              final r = await askText(context, 'Currency sign', initial: cfg.currency, hint: '৳ or Tk');
              if (r == null) return;
              cfg.currency = r.trim();
              await _saved();
            },
          ),
          const SectionTitle('Messages'),
          ListTile(
            leading: const Icon(Icons.message_outlined),
            title: const Text('Message templates'),
            subtitle: const Text('Renewal, payment and account messages'),
            onTap: () => push<void>(context, const TemplatesPage()),
          ),
          const SectionTitle('Security'),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('App PIN'),
            subtitle: Text(cfg.pin.isEmpty ? 'Off' : 'On'),
            onTap: _pinDialog,
          ),
          const SectionTitle('Backup'),
          ListTile(
            leading: const Icon(Icons.copy_all_outlined),
            title: const Text('Copy backup'),
            subtitle: const Text('Copies all data as text. Paste it in a safe place (e.g. Google Keep).'),
            onTap: () async {
              final text = await DB.exportJson();
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) toast(context, 'Backup copied. Paste it somewhere safe.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore from backup'),
            subtitle: const Text('Paste backup text. This replaces all current data.'),
            onTap: _restore,
          ),
          const SectionTitle('About'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Renewal Manager'),
            subtitle: Text('Data is on this phone, plus an encrypted backup in your own Google Firebase when signed in.'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDays() async {
    final days = [...cfg.reminderDays]..sort((a, b) => b.compareTo(a));
    final r = await askText(context, 'Days before the end date',
        initial: days.join(', '), hint: 'e.g. 2, 1, 0   (0 = on the day)');
    if (r == null) return;
    cfg.reminderDays = r
        .split(RegExp(r'[,\s]+'))
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .where((e) => e >= 0 && e <= 60)
        .toSet()
        .toList();
    await _saved();
  }

  Future<void> _pickTheme() async {
    final r = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Theme'),
        children: [
          for (final e in const {'system': 'Same as phone', 'light': 'Light', 'dark': 'Dark'}.entries)
            ListTile(
              leading: Icon(cfg.themeMode == e.key ? Icons.radio_button_checked : Icons.radio_button_off),
              title: Text(e.value),
              onTap: () => Navigator.pop(c, e.key),
            ),
        ],
      ),
    );
    if (r == null) return;
    cfg.themeMode = r;
    await cfg.save();
    themeVersion.value++;
    if (mounted) setState(() {});
  }

  Widget _listTile(String title, IconData icon, List<String> items, void Function(List<String>) set,
      {String? help, bool Function(String)? validate}) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(items.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () async {
        await push<void>(
          context,
          ListEditorPage(
            title: title,
            items: items,
            help: help,
            validate: validate,
            onSave: (v) async {
              set(v);
              await cfg.save();
            },
          ),
        );
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _pinDialog() async {
    final ctrl = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(cfg.pin.isEmpty ? 'Set app PIN' : 'Change app PIN'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          maxLength: 6,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(hintText: '4 to 6 digits'),
        ),
        actions: [
          if (cfg.pin.isNotEmpty)
            TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Turn off')),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
        ],
      ),
    );
    if (r == null) return;
    if (r.isNotEmpty && r.length < 4) {
      if (mounted) toast(context, 'PIN must be 4 to 6 digits');
      return;
    }
    cfg.pin = r;
    await _saved();
    if (mounted) toast(context, r.isEmpty ? 'PIN turned off' : 'PIN saved. Don\'t forget it!');
  }

  Future<void> _restore() async {
    final text = await askText(context, 'Paste backup text', hint: 'Paste here', maxLines: 6);
    if (text == null || text.trim().isEmpty || !mounted) return;
    if (!await confirm(context, 'Replace all data?',
        'All current customers, accounts and dues will be replaced by the backup.',
        yes: 'Restore')) {
      return;
    }
    try {
      await DB.importJson(text);
      await cfg.load();
      dataChanged();
      if (mounted) {
        setState(() {});
        toast(context, 'Backup restored');
      }
    } catch (e) {
      if (mounted) toast(context, 'Could not restore: $e');
    }
  }
}

class ListEditorPage extends StatefulWidget {
  const ListEditorPage({
    super.key,
    required this.title,
    required this.items,
    required this.onSave,
    this.help,
    this.validate,
  });

  final String title;
  final List<String> items;
  final Future<void> Function(List<String>) onSave;
  final String? help;
  final bool Function(String)? validate;

  @override
  State<ListEditorPage> createState() => _ListEditorPageState();
}

class _ListEditorPageState extends State<ListEditorPage> {
  late List<String> items = [...widget.items];
  final ctrl = TextEditingController();

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final v = ctrl.text.trim();
    if (v.isEmpty) return;
    final check = widget.validate;
    if (check != null && !check(v)) {
      toast(context, widget.help ?? 'Not valid');
      return;
    }
    if (items.contains(v)) {
      toast(context, 'Already in the list');
      return;
    }
    setState(() {
      items.add(v);
      ctrl.clear();
    });
    await widget.onSave(items);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          if (widget.help != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Text(widget.help!)),
          Expanded(
            child: ReorderableListView(
              padding: const EdgeInsets.only(top: 8),
              onReorder: (from, to) async {
                setState(() {
                  if (to > from) to--;
                  final it = items.removeAt(from);
                  items.insert(to, it);
                });
                await widget.onSave(items);
              },
              children: [
                for (final it in items)
                  ListTile(
                    key: ValueKey(it),
                    title: Text(it),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        setState(() => items.remove(it));
                        await widget.onSave(items);
                      },
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      decoration: const InputDecoration(hintText: 'Add new', border: OutlineInputBorder()),
                      onSubmitted: (_) => _add(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: _add, icon: const Icon(Icons.add)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TemplatesPage extends StatefulWidget {
  const TemplatesPage({super.key});

  @override
  State<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends State<TemplatesPage> {
  final renew = TextEditingController(text: cfg.tplRenew);
  final renewShared = TextEditingController(text: cfg.tplRenewShared);
  final due = TextEditingController(text: cfg.tplDue);
  final account = TextEditingController(text: cfg.tplAccount);

  @override
  void dispose() {
    renew.dispose();
    renewShared.dispose();
    due.dispose();
    account.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, String def, String help) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          TextField(
            controller: c,
            maxLines: 7,
            minLines: 4,
            decoration: InputDecoration(labelText: label, helperText: help, border: const OutlineInputBorder()),
          ),
          TextButton(onPressed: () => setState(() => c.text = def), child: const Text('Reset to default')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Message templates')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Words in { } are filled in for you. For example {name} becomes the customer\'s name.'),
          const SizedBox(height: 16),
          _field('Renewal – personal and family', renew, defaultRenewTpl, '{name} {product} {date} {when} {details}'),
          _field('Renewal – shared (Netflix, ChatGPT…)', renewShared, defaultRenewSharedTpl,
              '{name} {product} {date} {when} {details}'),
          _field('Payment message', due, defaultDueTpl, '{name} {product} {amount} {mails} {date}'),
          _field('Account update message', account, defaultAccountTpl,
              '{name} {product} {login} {password} {profile}'),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: () async {
                cfg.tplRenew = renew.text;
                cfg.tplRenewShared = renewShared.text;
                cfg.tplDue = due.text;
                cfg.tplAccount = account.text;
                await cfg.save();
                if (context.mounted) {
                  toast(context, 'Templates saved');
                  Navigator.pop(context);
                }
              },
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}

class SetupGuidePage extends StatelessWidget {
  const SetupGuidePage({super.key});

  static const _steps = [
    ('Allow notifications', 'Tap the button below and press Allow.'),
    ('Allow background running',
        'Phone Settings → Battery → Background power consumption management → Renewals → Allow (or "Don\'t restrict").'),
    ('Turn on Autostart',
        'Phone Settings → Apps → Autostart (on some Vivo: i Manager → App management → Autostart) → turn on Renewals.'),
    ('Allow alarms & reminders',
        'Phone Settings → Apps → Special app access → Alarms & reminders → Renewals → Allow.'),
    ('Allow full screen alerts',
        'Phone Settings → Apps → Special app access → Full screen notifications (or "Display over other apps") → Renewals → Allow.'),
    ('Notification sound on',
        'Phone Settings → Notifications & status bar → App notifications → Renewals → turn ON Sound, Banners (pop-up) and Lock screen.'),
    ('Lock the app in Recents',
        'Open recent apps, pull down the Renewals card (or tap the lock icon) so it is not cleared.'),
    ('Test it',
        'Tap "Test in 1 minute", close the app, lock the phone and wait. You should get the notification, then the alarm.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phone setup guide')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Vivo, Oppo, Xiaomi and some other phones stop apps in the background to save battery. '
            'Do these steps once so reminders always come on time, with sound.',
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _steps.length; i++)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(_steps[i].$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(_steps[i].$2)),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Allow notifications'),
            onPressed: () => Notifier.askPermissions(),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.timer_outlined),
            label: const Text('Test in 1 minute'),
            onPressed: () async {
              await Notifier.askPermissions();
              await Notifier.testIn(const Duration(minutes: 1));
              if (context.mounted) toast(context, 'Test set. Close the app and lock the phone.');
            },
          ),
          const SizedBox(height: 8),
          const Text('Menu names can be a little different on each phone model.',
              style: TextStyle(fontStyle: FontStyle.italic)),
        ],
      ),
    );
  }
}


class SoundPage extends StatefulWidget {
  const SoundPage({super.key, required this.alarm});

  final bool alarm;

  @override
  State<SoundPage> createState() => _SoundPageState();
}

class _SoundPageState extends State<SoundPage> {
  String get current => widget.alarm ? cfg.alarmSound : cfg.notifSound;

  Future<void> _play(String id) async {
    await Notifier.askPermissions();
    if (widget.alarm) {
      await Notifier.previewAlarm(id);
      if (mounted) toast(context, 'Playing… tap Stop on the alarm notification, or press Stop here.');
    } else {
      await Notifier.previewNotification(id);
    }
  }

  @override
  void dispose() {
    if (widget.alarm) Notifier.stopTestAlarm();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.alarm ? 'Alarm sound' : 'Notification sound'),
        actions: [
          if (widget.alarm)
            TextButton.icon(
              icon: const Icon(Icons.stop_circle_outlined),
              label: const Text('Stop'),
              onPressed: () => Notifier.stopTestAlarm(),
            ),
        ],
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Tap a sound to choose it and hear it. Make sure the phone is not on silent.'),
          ),
          for (final e in soundNames.entries)
            ListTile(
              leading: Icon(
                current == e.key ? Icons.check_circle : Icons.music_note_outlined,
                color: current == e.key ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(e.value),
              trailing: IconButton(
                tooltip: 'Play',
                icon: const Icon(Icons.play_circle_outline),
                onPressed: () => _play(e.key),
              ),
              onTap: () async {
                setState(() {
                  if (widget.alarm) {
                    cfg.alarmSound = e.key;
                  } else {
                    cfg.notifSound = e.key;
                  }
                });
                await cfg.save();
                dataChanged();
                await _play(e.key);
              },
            ),
        ],
      ),
    );
  }
}

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  Future<void> _edit(ProductInfo? p) async {
    final r = await push<ProductInfo>(context, ProductEditPage(product: p));
    if (r == null) return;
    setState(() {
      if (p == null) cfg.productInfos.add(r);
    });
    await cfg.save();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final list = cfg.productInfos;
    return Scaffold(
      appBar: AppBar(title: const Text('Products')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(null),
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
      ),
      body: ReorderableListView(
        padding: const EdgeInsets.only(bottom: 90),
        header: const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text('Set each product once. Notes and accounts then fill themselves in. '
              'Hold and drag to change the order.'),
        ),
        onReorder: (from, to) async {
          setState(() {
            if (to > from) to--;
            final it = list.removeAt(from);
            list.insert(to, it);
          });
          await cfg.save();
        },
        children: [
          for (final p in list)
            ListTile(
              key: ObjectKey(p),
              leading: CircleAvatar(child: Text(p.name.isEmpty ? '?' : p.name[0].toUpperCase())),
              title: Text(p.name),
              subtitle: Text([
                p.type == 'personal' ? 'Personal' : 'Shared',
                p.duration,
                if (p.price > 0) money(p.price),
                if (p.style == 'profiles') '${p.profiles} profiles × ${p.perProfile}',
                if (p.style == 'family') 'Family ${p.perProfile}',
                if (p.style == 'login') 'Shared login ${p.perProfile}',
              ].join(' · ')),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirm(context, 'Delete ${p.name}?', 'Old notes keep their product name.')) return;
                  setState(() => list.remove(p));
                  await cfg.save();
                },
              ),
              onTap: () => _edit(p),
            ),
        ],
      ),
    );
  }
}

class ProductEditPage extends StatefulWidget {
  const ProductEditPage({super.key, this.product});

  final ProductInfo? product;

  @override
  State<ProductEditPage> createState() => _ProductEditPageState();
}

class _ProductEditPageState extends State<ProductEditPage> {
  late final name = TextEditingController(text: widget.product?.name ?? '');
  late final price = TextEditingController(text: numText(widget.product?.price ?? 0));
  late String type = widget.product?.type ?? 'shared';
  late String duration = widget.product?.duration ?? '1 month';
  late int profiles = widget.product?.profiles ?? 5;
  late int perProfile = widget.product?.perProfile ?? 2;
  late String style = widget.product?.style ?? 'profiles';
  late bool hasStorage = widget.product?.hasStorage ?? false;
  late final loginTpl = TextEditingController(text: widget.product?.loginMessage ?? defaultLoginTpl);

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    loginTpl.dispose();
    super.dispose();
  }

  Widget _counter(String label, int value, int min, ValueChanged<int> onChanged) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton.outlined(
            onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove)),
        SizedBox(width: 44, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18))),
        IconButton.outlined(onPressed: () => onChanged(value + 1), icon: const Icon(Icons.add)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.product == null ? 'Add product' : 'Edit product')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Product name', border: OutlineInputBorder()),
          ),
          const FieldLabel('Usually sold as'),
          ChoiceWrap(
            options: const ['Shared', 'Personal'],
            selected: type == 'personal' ? 'Personal' : 'Shared',
            onSelected: (v) => setState(() => type = v.toLowerCase()),
          ),
          const FieldLabel('Usual length'),
          ChoiceWrap(options: cfg.durations, selected: duration, onSelected: (v) => setState(() => duration = v)),
          const FieldLabel('Usual price (for Due notes)'),
          TextField(
            controller: price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(prefixText: '${cfg.currency} ', border: const OutlineInputBorder()),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Has storage (GB)'),
            subtitle: const Text('Show GB next to each mail (Google storage)'),
            value: hasStorage,
            onChanged: (v) => setState(() => hasStorage = v),
          ),
          const FieldLabel('Account style'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in const {'profiles': 'Profiles', 'family': 'Family members', 'login': 'Shared login'}.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: style == e.key,
                  onSelected: (_) => setState(() => style = e.key),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (style == 'profiles') ...[
            _counter('Profiles', profiles, 1, (v) => setState(() => profiles = v)),
            const SizedBox(height: 8),
            _counter('People per profile', perProfile, 1, (v) => setState(() => perProfile = v)),
          ] else
            _counter(style == 'family' ? 'Family spots' : 'People sharing', perProfile, 1,
                (v) => setState(() => perProfile = v)),
          const FieldLabel('Login message (sent with "Send login")'),
          TextField(
            controller: loginTpl,
            maxLines: 10,
            minLines: 5,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              helperText: '{name} {product} {login} {password} {profile} {pin} {email} {date}',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => loginTpl.text = style == 'family' ? defaultFamilyTpl : defaultLoginTpl),
              child: const Text('Reset to default'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty) {
                    toast(context, 'Write the product name');
                    return;
                  }
                  final p = widget.product ?? ProductInfo(name: '');
                  p.name = name.text.trim();
                  p.type = type;
                  p.duration = duration;
                  p.price = parseNum(price.text);
                  p.profiles = style == 'profiles' ? profiles : 0;
                  p.perProfile = perProfile;
                  p.style = style;
                  p.hasStorage = hasStorage;
                  final def = style == 'family' ? defaultFamilyTpl : defaultLoginTpl;
                  p.loginTpl = loginTpl.text.trim() == def.trim() ? '' : loginTpl.text;
                  Navigator.pop(context, p);
                },
                child: const Text('Save'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// Google sign-in and automatic backup, like Google Keep.
class GoogleBackupCard extends StatefulWidget {
  const GoogleBackupCard({super.key});

  @override
  State<GoogleBackupCard> createState() => _GoogleBackupCardState();
}

class _GoogleBackupCardState extends State<GoogleBackupCard> {
  bool working = false;

  Future<void> _signIn() async {
    setState(() => working = true);
    await googleSignInFlow(context);
    if (mounted) setState(() => working = false);
  }

  Future<void> _restoreNow({bool ask = true}) async {
    if (ask &&
        !await confirm(context, 'Restore from Google?',
            'All data on this phone will be replaced by your Google backup.',
            yes: 'Restore')) {
      return;
    }
    setState(() => working = true);
    final err = await Cloud.restore();
    if (err == null) {
      await cfg.load();
      themeVersion.value++;
      dataChanged();
    }
    if (!mounted) return;
    setState(() => working = false);
    toast(context, err ?? 'Backup restored');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Cloud.status,
      builder: (context, _, __) {
        final user = Cloud.user;
        if (user == null) {
          return ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('Sign in with Google'),
            subtitle: Text(Cloud.ready
                ? 'Automatic, encrypted backup – like Google Keep. Sign in on a new phone to get everything back.'
                : (Cloud.lastError ?? 'Google backup is not available')),
            trailing: working ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)) : null,
            onTap: working || !Cloud.ready ? null : _signIn,
          );
        }
        final last = Cloud.lastBackup;
        return Column(
          children: [
            ListTile(
              leading: const Icon(Icons.cloud_done_outlined, color: Colors.green),
              title: Text('Backed up to ${user.email ?? 'Google'}'),
              subtitle: Text(Cloud.busy || working
                  ? 'Working…'
                  : Cloud.lastError ??
                      (last == null
                          ? 'Every change is backed up automatically.'
                          : 'Last backup: ${fmtDate(last)} ${fmtTime(last.hour, last.minute)}')),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.backup_outlined),
                    label: const Text('Back up now'),
                    onPressed: working || Cloud.busy
                        ? null
                        : () async {
                            final err = await Cloud.backupNow();
                            if (context.mounted) toast(context, err ?? 'Backed up');
                          },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restore),
                    label: const Text('Restore'),
                    onPressed: working ? null : () => _restoreNow(),
                  ),
                  TextButton(
                    onPressed: working
                        ? null
                        : () async {
                            if (await confirm(context, 'Sign out?',
                                'Automatic backup stops. Your data stays on this phone and in your backup.',
                                yes: 'Sign out')) {
                              await Cloud.signOut();
                            }
                          },
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}


/// "Continue with Google": signs in, then restores or backs up (like Google Keep).
Future<bool> googleSignInFlow(BuildContext context) async {
  final err = await Cloud.signIn();
  if (!context.mounted) return false;
  if (err != null) {
    toast(context, err);
    return false;
  }
  final cloudTime = await Cloud.cloudBackupTime();
  final local = await DB.customers();
  if (!context.mounted) return true;
  Future<void> restore() async {
    final e = await Cloud.restore();
    if (e == null) {
      await cfg.load();
      themeVersion.value++;
      dataChanged();
    }
    if (context.mounted) toast(context, e ?? 'Your data is back');
  }

  if (cloudTime != null && local.isEmpty) {
    await restore();
  } else if (cloudTime != null) {
    final r = await confirm(context, 'Backup found',
        'This Google account already has a backup from ${fmtDate(cloudTime)}.\n\n'
            'Restore it (replace this phone\'s data), or keep this phone\'s data and back it up?',
        yes: 'Restore backup');
    if (r) {
      await restore();
    } else {
      await Cloud.backupNow();
    }
  } else {
    await Cloud.backupNow();
  }
  return true;
}
