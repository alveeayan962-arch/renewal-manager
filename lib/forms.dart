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

// ================= Sale / subscription =================
class SaleForm extends StatefulWidget {
  const SaleForm({super.key, this.sub, this.customer, this.accountId, this.profileId});

  final Sub? sub;
  final Customer? customer;
  final int? accountId;
  final int? profileId;

  @override
  State<SaleForm> createState() => _SaleFormState();
}

class _SaleFormState extends State<SaleForm> {
  int? customerId;
  String customerName = '';
  final product = TextEditingController();
  final price = TextEditingController();
  final cost = TextEditingController();
  final note = TextEditingController();
  final paidNow = TextEditingController();
  final ownLogin = TextEditingController();
  String type = 'shared';

  int? accountId;
  String accountTitle = '';
  List<Profile> profiles = [];
  int? profileId;

  DateTime start = today();
  late DateTime expiry;
  String? duration;

  String payment = 'Paid';
  DateTime? promised;
  String? method;
  bool saving = false;

  bool get isEdit => widget.sub != null;

  @override
  void initState() {
    super.initState();
    final s = widget.sub;
    if (s != null) {
      customerId = s.customerId;
      customerName = s.customerName;
      product.text = s.product;
      price.text = numText(s.price);
      cost.text = numText(s.cost);
      note.text = s.note;
      start = s.start;
      expiry = s.expiry;
      accountId = s.accountId;
      profileId = s.profileId;
      type = s.type;
      ownLogin.text = s.login;
    } else {
      final c = widget.customer;
      if (c != null) {
        customerId = c.id;
        customerName = c.name;
      }
      accountId = widget.accountId;
      profileId = widget.profileId;
      duration = cfg.durations.contains('1 month')
          ? '1 month'
          : (cfg.durations.isNotEmpty ? cfg.durations.first : null);
      final d = duration;
      expiry = (d == null ? null : applyDuration(start, d)) ??
          DateTime(start.year, start.month + 1, start.day);
    }
    method = cfg.methods.isNotEmpty ? cfg.methods.first : null;
    final a = accountId;
    if (a != null) _loadAccount(a, keepProfile: true);
  }

  @override
  void dispose() {
    product.dispose();
    price.dispose();
    cost.dispose();
    note.dispose();
    paidNow.dispose();
    ownLogin.dispose();
    super.dispose();
  }

  Future<void> _loadAccount(int id, {required bool keepProfile}) async {
    final a = await DB.account(id);
    final ps = await DB.profiles(id);
    if (!mounted) return;
    setState(() {
      accountTitle = a?.title ?? '';
      profiles = ps;
      if (!keepProfile) profileId = null;
      if (a != null && product.text.trim().isEmpty) product.text = a.service;
    });
  }

  Future<void> _pickCustomer() async {
    final c = await pickCustomer(context);
    if (c == null) return;
    setState(() {
      customerId = c.id;
      customerName = c.name;
    });
  }

  Future<void> _pickAccount() async {
    final id = await pickAccountId(context);
    if (id == null) return;
    if (id == 0) {
      setState(() {
        accountId = null;
        accountTitle = '';
        profiles = [];
        profileId = null;
      });
      return;
    }
    setState(() => accountId = id);
    await _loadAccount(id, keepProfile: false);
  }

  Future<void> _save() async {
    if (customerId == null) {
      toast(context, 'Please choose a customer');
      return;
    }
    if (product.text.trim().isEmpty) {
      toast(context, 'Please write the product');
      return;
    }
    setState(() => saving = true);
    final s = Sub(
      id: widget.sub?.id,
      customerId: customerId!,
      product: product.text.trim(),
      accountId: type == 'personal' ? null : accountId,
      profileId: type == 'personal' ? null : profileId,
      type: type,
      login: type == 'personal' ? ownLogin.text.trim() : '',
      start: start,
      expiry: expiry,
      price: parseNum(price.text),
      cost: parseNum(cost.text),
      active: widget.sub?.active ?? true,
      note: note.text.trim(),
    );
    final id = await DB.saveSub(s);
    if (!isEdit && payment != 'Paid' && s.price > 0) {
      final dueId = await DB.saveDue(Due(
        customerId: s.customerId,
        title: s.product,
        total: s.price,
        promised: promised,
        created: today(),
      ));
      final p = parseNum(paidNow.text);
      if (payment == 'Part paid' && p > 0) {
        await DB.addPayment(Payment(dueId: dueId, amount: p, method: method ?? '', date: today()));
      }
    }
    dataChanged();
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit subscription' : 'New sale')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const FieldLabel('Customer'),
          PickerTile(
            icon: Icons.person_outline,
            text: customerName.isEmpty ? 'Choose customer' : customerName,
            onTap: isEdit ? null : _pickCustomer,
          ),
          const FieldLabel('Product'),
          TextField(controller: product, decoration: _dec('Product', hint: 'e.g. Netflix'),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          ChoiceWrap(
            options: cfg.products,
            selected: product.text,
            onSelected: (v) => setState(() => product.text = v),
          ),
          const FieldLabel('Type'),
          ChoiceWrap(
            options: const ['Shared', 'Personal'],
            selected: type == 'personal' ? 'Personal' : 'Shared',
            onSelected: (v) => setState(() => type = v.toLowerCase()),
          ),
          if (type == 'personal') ...[
            _gap,
            TextField(
              controller: ownLogin,
              keyboardType: TextInputType.emailAddress,
              decoration: _dec('Their account email (optional)'),
            ),
          ],
          if (type != 'personal') ...[
            const FieldLabel('Shared account (optional)'),
            PickerTile(
              icon: Icons.manage_accounts_outlined,
              text: accountId == null ? 'No shared account' : accountTitle,
              onTap: _pickAccount,
            ),
          ],
          if (type != 'personal' && profiles.isNotEmpty) ...[
            const FieldLabel('Profile'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final p in profiles)
                  ChoiceChip(
                    label: Text(p.name),
                    selected: profileId == p.id,
                    onSelected: (_) => setState(() => profileId = profileId == p.id ? null : p.id),
                  ),
              ],
            ),
          ],
          const FieldLabel('Time'),
          DateField(
            label: 'Start date',
            value: start,
            onChanged: (d) {
              if (d == null) return;
              setState(() {
                start = d;
                final dur = duration;
                if (dur != null) expiry = applyDuration(start, dur) ?? expiry;
              });
            },
          ),
          const SizedBox(height: 10),
          ChoiceWrap(
            options: cfg.durations,
            selected: duration,
            onSelected: (v) => setState(() {
              duration = v;
              expiry = applyDuration(start, v) ?? expiry;
            }),
          ),
          _gap,
          DateField(
            label: 'Expiry date',
            value: expiry,
            onChanged: (d) {
              if (d == null) return;
              setState(() {
                expiry = d;
                duration = null;
              });
            },
          ),
          const FieldLabel('Money'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dec('Selling price'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: cost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dec('My cost (optional)'),
                ),
              ),
            ],
          ),
          if (!isEdit) ...[
            const FieldLabel('Payment'),
            ChoiceWrap(
              options: const ['Paid', 'Not paid', 'Part paid'],
              selected: payment,
              onSelected: (v) => setState(() => payment = v),
            ),
            if (payment == 'Part paid') ...[
              _gap,
              TextField(
                controller: paidNow,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: _dec('Paid now'),
              ),
              const SizedBox(height: 8),
              ChoiceWrap(options: cfg.methods, selected: method, onSelected: (v) => setState(() => method = v)),
            ],
            if (payment != 'Paid') ...[
              _gap,
              DateField(
                label: 'Will pay the rest on',
                value: promised,
                allowClear: true,
                onChanged: (d) => setState(() => promised = d),
              ),
            ],
          ],
          const FieldLabel('Note (optional)'),
          TextField(controller: note, maxLines: 2, decoration: _dec('Note')),
          _saveButton(saving ? null : _save),
        ],
      ),
    );
  }
}

// ================= Due =================
class DueForm extends StatefulWidget {
  const DueForm({super.key, this.due, this.customer});

  final Due? due;
  final Customer? customer;

  @override
  State<DueForm> createState() => _DueFormState();
}

class _DueFormState extends State<DueForm> {
  int? customerId;
  String customerName = '';
  final title = TextEditingController();
  final total = TextEditingController();
  final paidNow = TextEditingController();
  final note = TextEditingController();
  DateTime? promised;
  String? method;
  bool saving = false;

  bool get isEdit => widget.due != null;

  @override
  void initState() {
    super.initState();
    final d = widget.due;
    if (d != null) {
      customerId = d.customerId;
      customerName = d.customerName;
      title.text = d.title;
      total.text = numText(d.total);
      note.text = d.note;
      promised = d.promised;
    } else if (widget.customer != null) {
      customerId = widget.customer!.id;
      customerName = widget.customer!.name;
    }
    method = cfg.methods.isNotEmpty ? cfg.methods.first : null;
  }

  @override
  void dispose() {
    title.dispose();
    total.dispose();
    paidNow.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (customerId == null) {
      toast(context, 'Please choose a customer');
      return;
    }
    final t = parseNum(total.text);
    if (t <= 0) {
      toast(context, 'Please write the total amount');
      return;
    }
    setState(() => saving = true);
    final d = Due(
      id: widget.due?.id,
      customerId: customerId!,
      title: title.text.trim(),
      total: t,
      promised: promised,
      created: widget.due?.created ?? today(),
      note: note.text.trim(),
    );
    final id = await DB.saveDue(d);
    final p = parseNum(paidNow.text);
    if (!isEdit && p > 0) {
      await DB.addPayment(Payment(dueId: id, amount: p, method: method ?? '', date: today()));
    }
    dataChanged();
    if (mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit due' : 'New due')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const FieldLabel('Customer'),
          PickerTile(
            icon: Icons.person_outline,
            text: customerName.isEmpty ? 'Choose customer' : customerName,
            onTap: isEdit
                ? null
                : () async {
                    final c = await pickCustomer(context);
                    if (c == null) return;
                    setState(() {
                      customerId = c.id;
                      customerName = c.name;
                    });
                  },
          ),
          const FieldLabel('For what'),
          TextField(controller: title, decoration: _dec('For what', hint: 'e.g. Netflix 1 month'),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          ChoiceWrap(
            options: cfg.products,
            selected: title.text,
            onSelected: (v) => setState(() => title.text = v),
          ),
          const FieldLabel('Money'),
          TextField(
            controller: total,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: _dec('Total amount'),
          ),
          if (!isEdit) ...[
            _gap,
            TextField(
              controller: paidNow,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _dec('Already paid (optional)'),
            ),
            const SizedBox(height: 8),
            ChoiceWrap(options: cfg.methods, selected: method, onSelected: (v) => setState(() => method = v)),
          ],
          const FieldLabel('When will they pay?'),
          DateField(
            label: 'Promised date',
            value: promised,
            allowClear: true,
            onChanged: (d) => setState(() => promised = d),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final n in const [1, 2, 3, 7])
                ActionChip(
                  label: Text(n == 1 ? 'Tomorrow' : 'In $n days'),
                  onPressed: () => setState(() {
                    final t = today();
                    promised = DateTime(t.year, t.month, t.day + n);
                  }),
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
            onSelected: (v) => setState(() => service.text = v),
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
