import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
          const SectionTitle('Look'),
          ListTile(
            leading: const Icon(Icons.dark_mode_outlined),
            title: const Text('Theme'),
            subtitle: Text(const {'system': 'Same as phone', 'light': 'Light', 'dark': 'Dark'}[cfg.themeMode] ??
                'Same as phone'),
            onTap: _pickTheme,
          ),
          const SectionTitle('Reminders'),
          ListTile(
            leading: const Icon(Icons.event_repeat),
            title: const Text('Remind me before expiry'),
            subtitle: Text(days.isEmpty
                ? 'Off'
                : '${days.map((d) => d == 0 ? 'on the day' : '$d day${d == 1 ? '' : 's'} before').join(', ')}'),
            onTap: () async {
              final r = await askText(context, 'Days before expiry',
                  initial: days.join(', '), hint: 'e.g. 2, 1, 0   (0 = on the day)');
              if (r == null) return;
              final list = r
                  .split(RegExp(r'[,\s]+'))
                  .map((e) => int.tryParse(e.trim()))
                  .whereType<int>()
                  .where((e) => e >= 0 && e <= 60)
                  .toSet()
                  .toList();
              cfg.reminderDays = list;
              await _saved();
            },
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Reminder time'),
            subtitle: Text(fmtTime(cfg.remindHour, cfg.remindMinute)),
            onTap: () => _pickTime(cfg.remindHour, cfg.remindMinute, (h, m) {
              cfg.remindHour = h;
              cfg.remindMinute = m;
            }),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Alert for each customer'),
            subtitle: const Text('One notification for every renewal and payment'),
            value: cfg.perItemAlerts,
            onChanged: (v) {
              cfg.perItemAlerts = v;
              _saved();
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.summarize_outlined),
            title: const Text('Daily summary'),
            subtitle: const Text('One notification with today\'s count'),
            value: cfg.summaryOn,
            onChanged: (v) {
              cfg.summaryOn = v;
              _saved();
            },
          ),
          if (cfg.summaryOn)
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Summary time'),
              subtitle: Text(fmtTime(cfg.summaryHour, cfg.summaryMinute)),
              onTap: () => _pickTime(cfg.summaryHour, cfg.summaryMinute, (h, m) {
                cfg.summaryHour = h;
                cfg.summaryMinute = m;
              }),
            ),
          SwitchListTile(
            secondary: const Icon(Icons.payments_outlined),
            title: const Text('Payment reminders'),
            subtitle: const Text('Remind me on the day a customer promised to pay'),
            value: cfg.dueAlerts,
            onChanged: (v) {
              cfg.dueAlerts = v;
              _saved();
            },
          ),
          if (cfg.dueAlerts)
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Remind again if not paid'),
              subtitle: Text(cfg.dueRepeatDays == 0
                  ? 'Only once'
                  : 'Every ${cfg.dueRepeatDays} day${cfg.dueRepeatDays == 1 ? '' : 's'} until paid'),
              onTap: () => _askNumber('Remind again every how many days?', cfg.dueRepeatDays,
                  '0 = only once', (v) => cfg.dueRepeatDays = v),
            ),
          ListTile(
            leading: const Icon(Icons.manage_accounts_outlined),
            title: const Text('My account reminder'),
            subtitle: Text('${cfg.accountRemindDays} days before my supplier account expires'),
            onTap: () => _askNumber('Days before my account expires', cfg.accountRemindDays, 'e.g. 3',
                (v) => cfg.accountRemindDays = v),
          ),
          const SectionTitle('Sound'),
          ListTile(
            leading: const Icon(Icons.music_note_outlined),
            title: const Text('Reminder sound'),
            subtitle: Text(soundNames[cfg.sound] ?? cfg.sound),
            onTap: () async {
              await push<void>(context, const SoundPage());
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.volume_up_outlined),
            title: const Text('Loud alarm sound'),
            subtitle: const Text('Uses alarm volume, so you hear it even if notifications are quiet'),
            value: cfg.loudSound,
            onChanged: (v) {
              cfg.loudSound = v;
              _saved();
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.repeat),
            title: const Text('Keep ringing until I check'),
            subtitle: const Text('Sound repeats until you open or swipe the notification'),
            value: cfg.insistent,
            onChanged: (v) {
              cfg.insistent = v;
              _saved();
            },
          ),
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Test notification now'),
            onTap: () async {
              await Notifier.askPermissions();
              await Notifier.showNow('Test reminder', 'Reminders are working. 👍');
            },
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Test in 1 minute'),
            subtitle: const Text('Tap, then close the app and lock the phone'),
            onTap: () async {
              await Notifier.askPermissions();
              await Notifier.testLater(const Duration(minutes: 1));
              if (context.mounted) toast(context, 'Test set for 1 minute from now. Close the app.');
            },
          ),
          ListTile(
            leading: const Icon(Icons.phonelink_setup),
            title: const Text('Phone setup guide'),
            subtitle: const Text('Do this once so reminders always come (Vivo etc.)'),
            onTap: () => push<void>(context, const SetupGuidePage()),
          ),
          const SectionTitle('Lists'),
          _listTile('Products', Icons.shopping_bag_outlined, cfg.products, (v) => cfg.products = v),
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
          const ListTile(
            leading: Icon(Icons.cloud_outlined),
            title: Text('Automatic Google backup'),
            subtitle: Text('Coming in the next update.'),
          ),
          const SectionTitle('About'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Renewal Manager'),
            subtitle: Text('Your data stays on this phone.'),
          ),
        ],
      ),
    );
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
  final due = TextEditingController(text: cfg.tplDue);
  final account = TextEditingController(text: cfg.tplAccount);

  @override
  void dispose() {
    renew.dispose();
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
          _field('Renewal message', renew, defaultRenewTpl, '{name} {product} {date} {price} {profile}'),
          _field('Payment message', due, defaultDueTpl, '{name} {product} {amount} {date}'),
          _field('Account update message', account, defaultAccountTpl,
              '{name} {product} {login} {password} {profile}'),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: () async {
                cfg.tplRenew = renew.text;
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
    ('Notification sound',
        'Phone Settings → Notifications & status bar → App notifications → Renewals → turn ON Allow notifications, Sound, Vibration, Banners (pop-up) and Lock screen. Tap the "Reminders" category and turn those on too.'),
    ('Lock the app in Recents',
        'Open recent apps, pull down the Renewals card (or tap the lock icon) so it is not cleared.'),
    ('Test it',
        'Tap "Test in 1 minute", close the app, lock the phone and wait. You should hear the alarm sound.'),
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
              await Notifier.testLater(const Duration(minutes: 1));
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
  const SoundPage({super.key});

  @override
  State<SoundPage> createState() => _SoundPageState();
}

class _SoundPageState extends State<SoundPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reminder sound')),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Tap a sound to hear it and choose it. Make sure your phone is not on silent.'),
          ),
          for (final e in soundNames.entries)
            ListTile(
              leading: Icon(
                cfg.sound == e.key ? Icons.check_circle : Icons.music_note_outlined,
                color: cfg.sound == e.key ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(e.value),
              trailing: IconButton(
                tooltip: 'Play',
                icon: const Icon(Icons.play_circle_outline),
                onPressed: () => Notifier.previewSound(e.key),
              ),
              onTap: () async {
                setState(() => cfg.sound = e.key);
                await cfg.save();
                dataChanged();
                await Notifier.askPermissions();
                await Notifier.previewSound(e.key);
              },
            ),
        ],
      ),
    );
  }
}
