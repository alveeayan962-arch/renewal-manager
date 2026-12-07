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
class AccountForm extends StatefulWidget {
  const AccountForm({super.key, this.account});

  final Account? account;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final service = TextEditingController();
  final login = TextEditingController();
  final password = TextEditingController();
  final supplier = TextEditingController();
  final cost = TextEditingController();
  final note = TextEditingController();
  final profileCount = TextEditingController(text: '5');
  final slots = TextEditingController(text: '2');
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
      login.text = a.login;
      password.text = a.password;
      supplier.text = a.supplier;
      cost.text = numText(a.cost);
      note.text = a.note;
      slots.text = a.slotsPerProfile.toString();
      expiry = a.expiry;
    }
  }

  @override
  void dispose() {
    for (final c in [service, login, password, supplier, cost, note, profileCount, slots]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (service.text.trim().isEmpty) {
      toast(context, 'Please write the service name');
      return;
    }
    setState(() => saving = true);
    final a = Account(
      id: widget.account?.id,
      service: service.text.trim(),
      login: login.text.trim(),
      password: password.text,
      supplier: supplier.text.trim(),
      cost: widget.account?.cost ?? 0,
      expiry: expiry,
      slotsPerProfile: (int.tryParse(slots.text.trim()) ?? 1).clamp(1, 50).toInt(),
      note: note.text.trim(),
    );
    final id = await DB.saveAccount(a,
        newProfiles: isEdit ? 0 : (int.tryParse(profileCount.text.trim()) ?? 0).clamp(0, 30).toInt());
    dataChanged();
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit account' : 'New shared account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: service, decoration: _dec('Service', hint: 'e.g. Netflix'),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          ChoiceWrap(
            options: cfg.products,
            selected: service.text,
            onSelected: (v) => setState(() {
              service.text = v;
              final info = cfg.product(v);
              if (info != null) {
                if (!isEdit) profileCount.text = '${info.profiles}';
                slots.text = '${info.perProfile}';
                if (expiry == null && isValidDuration(info.duration)) {
                  expiry = applyDuration(today(), info.duration);
                }
              }
            }),
          ),
          const FieldLabel('Login'),
          TextField(
            controller: login,
            keyboardType: TextInputType.emailAddress,
            decoration: _dec('Email / username'),
          ),
          _gap,
          TextField(
            controller: password,
            obscureText: !showPass,
            decoration: _dec('Password').copyWith(
              suffixIcon: IconButton(
                icon: Icon(showPass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => showPass = !showPass),
              ),
            ),
          ),
          const FieldLabel('Profiles'),
          Row(
            children: [
              if (!isEdit) ...[
                Expanded(
                  child: TextField(
                    controller: profileCount,
                    keyboardType: TextInputType.number,
                    decoration: _dec('How many profiles'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: TextField(
                  controller: slots,
                  keyboardType: TextInputType.number,
                  decoration: _dec('Users per profile'),
                ),
              ),
            ],
          ),
          if (!isEdit)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Use 0 profiles for accounts without profiles (e.g. ChatGPT). '
                  'You can add, rename or delete profiles later.'),
            ),
          const FieldLabel('My account'),
          TextField(controller: supplier, decoration: _dec('Bought from (optional)')),
          _gap,
          DateField(
            label: 'My account expires on',
            value: expiry,
            allowClear: true,
            onChanged: (d) => setState(() => expiry = d),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final d in cfg.durations)
                ActionChip(
                  label: Text('+$d'),
                  onPressed: () => setState(() => expiry = applyDuration(today(), d)),
                ),
            ],
          ),
          const FieldLabel('Note (optional)'),
          TextField(controller: note, maxLines: 2, decoration: _dec('Note')),
          _saveButton(saving ? null : _save),
        ],
      ),
    );
  }
}
