import 'package:flutter/material.dart';

import '../db.dart';
import '../widgets.dart';
import 'customers.dart';
import 'quick.dart';

class _RenewalsData {
  _RenewalsData(this.subs, this.customers);
  final List<Sub> subs;
  final List<Customer> customers;
}

/// All renewal notes: active, old customers, and the customer list.
class RenewalsTab extends StatefulWidget {
  const RenewalsTab({super.key});

  @override
  State<RenewalsTab> createState() => _RenewalsTabState();
}

class _RenewalsTabState extends State<RenewalsTab> {
  String view = 'Active';
  String q = '';

  Future<_RenewalsData> _load() async => _RenewalsData(await DB.subs(), await DB.customers());

  bool _match(String text) => q.isEmpty || text.toLowerCase().contains(q.toLowerCase());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Renewals'), actions: [settingsButton(context)]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => push<void>(context, const RenewalNotePage()),
        icon: const Icon(Icons.add),
        label: const Text('Renewal note'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name, number or product',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => q = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: ChoiceWrap(
              options: const ['Active', 'Old customers', 'All customers'],
              selected: view,
              onSelected: (v) => setState(() => view = v),
            ),
          ),
          Expanded(
            child: DataView<_RenewalsData>(
              load: _load,
              builder: (context, d) {
                if (view == 'All customers') {
                  final list = d.customers.where((c) => _match('${c.name} ${c.phone}')).toList();
                  if (list.isEmpty) return const EmptyView('No customers found.', icon: Icons.people_outline);
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 90),
                    itemCount: list.length,
                    itemBuilder: (_, i) => CustomerTile(list[i]),
                  );
                }
                final active = view == 'Active';
                final list = d.subs
                    .where((s) => s.active == active)
                    .where((s) => _match('${s.customerName} ${s.phone} ${s.product} ${s.place}'))
                    .toList();
                if (!active) list.sort((a, b) => b.expiry.compareTo(a.expiry));
                if (list.isEmpty) {
                  return EmptyView(
                    active
                        ? 'No renewal notes yet.\nTap "Renewal note" to add one.'
                        : 'No old customers.\nCustomers you mark "Not renewing" come here.\nYou can renew them again any time.',
                    icon: active ? Icons.autorenew : Icons.history,
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 90),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 16),
                  itemBuilder: (_, i) => SubTile(list[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
