import 'package:flutter/material.dart';

import '../db.dart';
import '../forms.dart';
import '../utils.dart';
import '../widgets.dart';
import 'quick.dart';
import 'due_note.dart';

class CustomersTab extends StatefulWidget {
  const CustomersTab({super.key});

  @override
  State<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<CustomersTab> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Customers'), actions: [settingsButton(context)]),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New customer',
        onPressed: () => push<void>(context, const CustomerForm()),
        child: const Icon(Icons.person_add_alt_1),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or number',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          Expanded(
            child: DataView<List<Customer>>(
              load: DB.customers,
              builder: (context, all) {
                if (all.isEmpty) {
                  return const EmptyView('No customers yet.\nTap the button below to add one.',
                      icon: Icons.people_outline);
                }
                final ql = q.toLowerCase();
                final list = all
                    .where((c) =>
                        ql.isEmpty || c.name.toLowerCase().contains(ql) || c.phone.contains(ql))
                    .toList();
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 90),
                  itemCount: list.length,
                  itemBuilder: (_, i) => CustomerTile(list[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class CustomerTile extends StatelessWidget {
  const CustomerTile(this.c);

  final Customer c;

  @override
  Widget build(BuildContext context) {
    final info = <String>[
      if (c.phone.isNotEmpty) c.phone,
      '${c.activeSubs} active',
      if (c.tag.isNotEmpty) c.tag,
    ].join(' · ');
    final chips = <Widget>[
      if (c.nextExpiry != null) expiryChip(c.nextExpiry!),
      if (c.due > 0.009) StatusChip('Due ${money(c.due)}', Colors.purple),
    ];
    return ListTile(
      leading: CircleAvatar(child: Text(c.name.isEmpty ? '?' : c.name[0].toUpperCase())),
      title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      isThreeLine: chips.isNotEmpty,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(info, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: chips),
          ],
        ],
      ),
      onTap: () => openCustomer(context, c.id!),
    );
  }
}

class _CustomerData {
  _CustomerData(this.customer, this.subs, this.dues);
  final Customer? customer;
  final List<Sub> subs;
  final List<Due> dues;
}

class CustomerPage extends StatelessWidget {
  const CustomerPage({super.key, required this.id});

  final int id;

  Future<_CustomerData> _load() async =>
      _CustomerData(await DB.customer(id), await DB.subs(customerId: id), await DB.dues(customerId: id));

  @override
  Widget build(BuildContext context) {
    return DataView<_CustomerData>(
      page: true,
      load: _load,
      builder: (context, d) {
        final c = d.customer;
        if (c == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Customer not found')));
        }
        final active = d.subs.where((s) => s.active).toList();
        final old = d.subs.where((s) => !s.active).toList();
        return Scaffold(
          appBar: AppBar(
            title: Text(c.name),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => push<void>(context, CustomerForm(customer: c)),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(context, 'Delete ${c.name}?',
                      'All subscriptions and dues of this customer will also be deleted.')) {
                    await DB.deleteCustomer(c.id!);
                    dataChanged();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Card(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.phone_outlined, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text(c.phone.isEmpty ? 'No number' : c.phone)),
                          if (c.phone.isNotEmpty) ...[
                            IconButton(
                              tooltip: 'Call',
                              icon: const Icon(Icons.call_outlined),
                              onPressed: () => callPhone(context, c.phone),
                            ),
                            IconButton(
                              tooltip: 'WhatsApp',
                              icon: const Icon(Icons.chat, color: whatsappGreen),
                              onPressed: () => openWhatsApp(context, c.phone, ''),
                            ),
                          ],
                        ],
                      ),
                      if (c.tag.isNotEmpty || c.due > 0.009)
                        Wrap(spacing: 6, children: [
                          if (c.tag.isNotEmpty) StatusChip(c.tag, Colors.blueGrey),
                          if (c.due > 0.009) StatusChip('Total due ${money(c.due)}', Colors.purple),
                        ]),
                      if (c.note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(c.note),
                      ],
                    ],
                  ),
                ),
              ),
              SectionTitle('Subscriptions', count: active.length),
              if (active.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('No active subscription.'),
                ),
              for (final s in active) SubTile(s, showCustomer: false),
              if (d.dues.isNotEmpty) ...[
                SectionTitle('Dues', count: d.dues.where((x) => x.isOpen).length),
                for (final x in d.dues) DueTile(x, showCustomer: false),
              ],
              if (old.isNotEmpty) ...[
                const SectionTitle('Stopped / old'),
                for (final s in old) SubTile(s, showCustomer: false),
              ],
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Due note'),
                      onPressed: () => push<void>(context, DueNotePage(customer: c)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Renewal note'),
                      onPressed: () => push<void>(context, RenewalNotePage(customer: c)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
