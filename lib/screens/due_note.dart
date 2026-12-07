import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../utils.dart';
import '../widgets.dart';

/// Due note: who owes money, how much, for what, and when they will pay.
class DueNotePage extends StatefulWidget {
  const DueNotePage({super.key, this.due, this.customer});

  final Due? due;
  final Customer? customer;

  @override
  State<DueNotePage> createState() => _DueNotePageState();
}

class _DueNotePageState extends State<DueNotePage> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final title = TextEditingController();
  final amount = TextEditingController();
  final paidNow = TextEditingController();
  final note = TextEditingController();
  List<Customer> customers = [];
  Customer? picked;
  DateTime? promised;
  String? method;
  bool saving = false;

  bool get isEdit => widget.due != null;

  @override
  void initState() {
    super.initState();
    final d = widget.due;
    if (d != null) {
      name.text = d.customerName;
      phone.text = d.phone;
      title.text = d.title;
      amount.text = numText(d.total);
      note.text = d.note;
      promised = d.promised;
    } else if (widget.customer != null) {
      picked = widget.customer;
      name.text = widget.customer!.name;
      phone.text = widget.customer!.phone;
    }
    method = cfg.methods.isNotEmpty ? cfg.methods.first : null;
    DB.customers().then((v) {
      if (mounted) setState(() => customers = v);
    });
  }

  @override
  void dispose() {
    for (final c in [name, phone, title, amount, paidNow, note]) {
      c.dispose();
    }
    super.dispose();
  }

  List<Customer> get _matches {
    final q = name.text.trim().toLowerCase();
    if (q.isEmpty || picked != null || isEdit) return const [];
    return customers.where((c) => c.name.toLowerCase().contains(q) || c.phone.contains(q)).take(5).toList();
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

  Future<void> _save() async {
    final n = name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Write or pick the customer name');
      return;
    }
    final total = parseNum(amount.text);
    if (total <= 0) {
      toast(context, 'Write the amount');
      return;
    }
    setState(() => saving = true);
    int customerId;
    if (isEdit) {
      customerId = widget.due!.customerId;
    } else {
      var c = picked;
      if (c == null) {
        for (final x in customers) {
          if (x.name.toLowerCase() == n.toLowerCase()) c = x;
        }
      }
      if (c == null) {
        customerId = await DB.saveCustomer(Customer(name: n, phone: phone.text.trim()));
      } else {
        customerId = c.id!;
        if (phone.text.trim().isNotEmpty && phone.text.trim() != c.phone) {
          c.phone = phone.text.trim();
          await DB.saveCustomer(c);
        }
      }
    }
    final id = await DB.saveDue(Due(
      id: widget.due?.id,
      customerId: customerId,
      title: title.text.trim(),
      total: total,
      promised: promised,
      created: widget.due?.created ?? today(),
      note: note.text.trim(),
    ));
    final p = parseNum(paidNow.text);
    if (!isEdit && p > 0) {
      await DB.addPayment(Payment(dueId: id, amount: p, method: method ?? '', date: today()));
    }
    dataChanged();
    if (!mounted) return;
    Navigator.pop(context, id);
    toast(context, 'Due saved: $n ${money(total - p)}');
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit due note' : 'Due note')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          const FieldLabel('Who'),
          if (!isEdit) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.contacts_outlined),
                label: const Text('Pick from phone contacts'),
                onPressed: _fromContacts,
              ),
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: name,
            enabled: !isEdit,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Name (or type it)',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.person_outline),
              suffixIcon: picked == null ? null : const Icon(Icons.check_circle, color: Colors.green),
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
          if (!isEdit) ...[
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
          ],
          const FieldLabel('For what'),
          ChoiceWrap(
            options: cfg.products,
            selected: title.text,
            onSelected: (v) => setState(() {
              title.text = v;
              final info = cfg.product(v);
              if (info != null && info.price > 0 && amount.text.trim().isEmpty) {
                amount.text = numText(info.price);
              }
            }),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: title,
            decoration: const InputDecoration(
                hintText: 'Or type (e.g. Netflix 1 month)', border: OutlineInputBorder(), isDense: true),
            onChanged: (_) => setState(() {}),
          ),
          const FieldLabel('Amount'),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(prefixText: '${cfg.currency} ', border: const OutlineInputBorder()),
          ),
          if (!isEdit) ...[
            const SizedBox(height: 10),
            TextField(
              controller: paidNow,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Already paid part (optional)',
                prefixText: '${cfg.currency} ',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
          const FieldLabel('Will pay on'),
          PromiseChips(value: promised, onChanged: (d) => setState(() => promised = d)),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('You get a reminder on this day, and every day after until it is paid.',
                style: TextStyle(fontSize: 12)),
          ),
          const FieldLabel('Note (optional)'),
          TextField(controller: note, maxLines: 2, decoration: const InputDecoration(border: OutlineInputBorder())),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + MediaQuery.of(context).viewInsets.bottom),
          child: SizedBox(
            height: 50,
            child: FilledButton(onPressed: saving ? null : _save, child: const Text('Save due note')),
          ),
        ),
      ),
    );
  }
}
