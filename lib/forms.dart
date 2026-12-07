import 'package:flutter/material.dart';

import 'config.dart';
import 'db.dart';
import 'utils.dart';
import 'widgets.dart';

const _gap = SizedBox(height: 12);

InputDecoration _dec(String label, {String? hint}) =>
    InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder());

Widget _saveButton(VoidCallback? onPressed, [String text = 'Save']) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 32),
      child: SizedBox(
        height: 52,
        child: FilledButton(onPressed: onPressed, child: Text(text)),
      ),
    );

// ================= Customer =================
class CustomerForm extends StatefulWidget {
  const CustomerForm({super.key, this.customer, this.initialName = ''});

  final Customer? customer;
  final String initialName;

  @override
  State<CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends State<CustomerForm> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final note = TextEditingController();
  String tag = '';
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    if (c != null) {
      name.text = c.name;
      phone.text = c.phone;
      note.text = c.note;
      tag = c.tag;
    } else {
      name.text = widget.initialName;
    }
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      toast(context, 'Please write a name');
      return;
    }
    setState(() => saving = true);
    final c = Customer(
      id: widget.customer?.id,
      name: name.text.trim(),
      phone: phone.text.trim(),
      tag: tag,
      note: note.text.trim(),
    );
    final id = await DB.saveCustomer(c);
    dataChanged();
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.customer == null ? 'New customer' : 'Edit customer')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: name,
            autofocus: widget.customer == null,
            textCapitalization: TextCapitalization.words,
            decoration: _dec('Name'),
          ),
          _gap,
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: _dec('WhatsApp number', hint: '01XXXXXXXXX'),
          ),
          const FieldLabel('Tag (optional)'),
          ChoiceWrap(
            options: cfg.tags,
            selected: tag,
            onSelected: (v) => setState(() => tag = tag == v ? '' : v),
          ),
          _gap,
          TextField(controller: note, maxLines: 3, decoration: _dec('Note (optional)')),
          _saveButton(saving ? null : _save),
        ],
      ),
    );
  }
}

// ================= Shared account =================
const Map<String, String> accountStyles = {
  'profiles': 'Profiles (Netflix, Prime)',
  'family': 'Family members (Google storage, YouTube)',
  'login': 'Shared login (ChatGPT, QuillBot)',
};

class AccountForm extends StatefulWidget {
  const AccountForm({super.key, this.account});

  final Account? account;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final service = TextEditingController();
  final plan = TextEditingController();
  final login = TextEditingController();
  final password = TextEditingController();
  final mailPassword = TextEditingController();
  final supplier = TextEditingController();
  final note = TextEditingController();
  int profiles = 5;
  int spots = 2;
  String style = 'profiles';
  bool active = true;
  DateTime? expiry;
  bool showPass = false;
  bool saving = false;

  bool get isEdit => widget.account != null;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    if (a != null) {
      service.text = a.service;
      plan.text = a.plan;
      login.text = a.login;
      password.text = a.password;
      mailPassword.text = a.mailPassword;
      supplier.text = a.supplier;
      note.text = a.note;
      spots = a.slotsPerProfile;
      style = a.style;
      active = !a.isDead;
      expiry = a.expiry;
    }
  }

  @override
  void dispose() {
    for (final c in [service, plan, login, password, mailPassword, supplier, note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _applyProduct(String v) {
    setState(() {
      service.text = v;
      final info = cfg.product(v);
      if (info == null) return;
      if (!isEdit) {
        style = info.style == 'profiles' && info.profiles == 0 ? 'login' : info.style;
        profiles = info.profiles > 0 ? info.profiles : 5;
      }
      spots = info.perProfile;
      if (expiry == null && isValidDuration(info.duration)) expiry = applyDuration(today(), info.duration);
    });
  }

  Future<void> _save() async {
    if (service.text.trim().isEmpty) {
      toast(context, 'Choose or write the product');
      return;
    }
    setState(() => saving = true);
    final old = widget.account;
    final a = Account(
      id: old?.id,
      service: service.text.trim(),
      plan: plan.text.trim(),
      login: login.text.trim(),
      password: password.text,
      mailPassword: mailPassword.text,
      supplier: supplier.text.trim(),
      cost: old?.cost ?? 0,
      expiry: expiry,
      slotsPerProfile: spots.clamp(1, 50).toInt(),
      style: style,
      status: active ? 'active' : 'dead',
      note: note.text.trim(),
    );
    final id = await DB.saveAccount(a, newProfiles: !isEdit && style == 'profiles' ? profiles : 0);
    dataChanged();
    if (mounted) Navigator.pop(context, id);
  }

  Widget _counter(String label, int value, int min, ValueChanged<int> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          IconButton.outlined(
              onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove)),
          SizedBox(width: 40, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18))),
          IconButton.outlined(onPressed: () => onChanged(value + 1), icon: const Icon(Icons.add)),
        ],
      ),
    );
  }

  Widget _secret(TextEditingController c, String label) => TextField(
        controller: c,
        obscureText: !showPass,
        decoration: _dec(label).copyWith(
          suffixIcon: IconButton(
            icon: Icon(showPass ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => showPass = !showPass),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit account' : 'New shared account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const FieldLabel('Product'),
          ChoiceWrap(options: cfg.products, selected: service.text, onSelected: _applyProduct),
          const SizedBox(height: 8),
          TextField(
            controller: service,
            decoration: _dec('Or type product name'),
            onChanged: (_) => setState(() {}),
          ),
          _gap,
          TextField(controller: plan, decoration: _dec('Plan (optional)', hint: '5 TB · 18 months')),
          const FieldLabel('How customers use it'),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in accountStyles.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: style == e.key,
                  onSelected: (_) => setState(() => style = e.key),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (style == 'profiles') ...[
            if (!isEdit) _counter('Profiles', profiles, 1, (v) => setState(() => profiles = v)),
            _counter('People per profile', spots, 1, (v) => setState(() => spots = v)),
            if (isEdit)
              const Text('Add, rename or delete profiles on the account page.', style: TextStyle(fontSize: 12)),
          ] else
            _counter(style == 'family' ? 'Family spots' : 'People sharing', spots, 1, (v) => setState(() => spots = v)),
          const FieldLabel('Login'),
          TextField(
            controller: login,
            keyboardType: TextInputType.emailAddress,
            decoration: _dec('Mail / username'),
          ),
          _gap,
          _secret(password, style == 'profiles' ? 'Account password (e.g. Netflix pass)' : 'Password'),
          _gap,
          _secret(mailPassword, 'Mail password (optional)'),
          const FieldLabel('My account'),
          DateField(
            label: 'My account ends on',
            value: expiry,
            allowClear: true,
            onChanged: (d) => setState(() => expiry = d),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final d in cfg.durations)
                ActionChip(label: Text('+$d'), onPressed: () => setState(() => expiry = applyDuration(today(), d))),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Account is working'),
            subtitle: Text(active ? 'Active ✅' : 'Dead ❌ – move members to another account'),
            value: active,
            onChanged: (v) => setState(() => active = v),
          ),
          TextField(controller: supplier, decoration: _dec('Bought from (optional)')),
          _gap,
          TextField(controller: note, maxLines: 2, decoration: _dec('Note (optional)')),
          _saveButton(saving ? null : _save),
        ],
      ),
    );
  }
}
