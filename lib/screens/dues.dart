import 'package:flutter/material.dart';

import '../db.dart';
import '../forms.dart';
import '../utils.dart';
import '../widgets.dart';
import 'due_note.dart';

class DuesTab extends StatefulWidget {
  const DuesTab({super.key});

  @override
  State<DuesTab> createState() => _DuesTabState();
}

class _DuesTabState extends State<DuesTab> {
  bool showPaid = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Due'), actions: [settingsButton(context)]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => push<void>(context, const DueNotePage()),
        icon: const Icon(Icons.add),
        label: const Text('Due note'),
      ),
      body: DataView<List<Due>>(
        load: () => DB.dues(),
        builder: (context, all) {
          final open = all.where((d) => d.isOpen).toList();
          final total = open.fold<double>(0, (a, d) => a + d.remaining);
          final late = open.where((d) => d.promised != null && daysLeft(d.promised!) < 0).length;
          final list = showPaid ? all : open;
          return ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              Card(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Total to collect'),
                            Text(
                              money(total),
                              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                    color: Colors.purple,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${open.length} people'),
                          if (late > 0) Text('$late late', style: const TextStyle(color: Colors.red)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Not paid'),
                      selected: !showPaid,
                      onSelected: (_) => setState(() => showPaid = false),
                    ),
                    ChoiceChip(
                      label: const Text('All'),
                      selected: showPaid,
                      onSelected: (_) => setState(() => showPaid = true),
                    ),
                  ],
                ),
              ),
              if (list.isEmpty)
                const EmptyView('Nobody owes you money right now.', icon: Icons.savings_outlined),
              for (final d in list) DueTile(d),
            ],
          );
        },
      ),
    );
  }
}

class _DueData {
  _DueData(this.due, this.payments);
  final Due? due;
  final List<Payment> payments;
}

class DuePage extends StatelessWidget {
  const DuePage({super.key, required this.id});

  final int id;

  Future<_DueData> _load() async => _DueData(await DB.due(id), await DB.payments(id));

  @override
  Widget build(BuildContext context) {
    return DataView<_DueData>(
      page: true,
      load: _load,
      builder: (context, data) {
        final d = data.due;
        if (d == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Due not found')));
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(d.customerName),
            actions: [
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => push<void>(context, DueNotePage(due: d)),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(context, 'Delete due?', 'Delete this due and its payments?')) {
                    await DB.deleteDue(d.id!);
                    dataChanged();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (d.title.isNotEmpty) Text(d.title, style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text('Total: ${money(d.total)}'),
                      Text('Paid: ${money(d.paid)}'),
                      Text('Still due: ${money(d.remaining > 0 ? d.remaining : 0)}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text('Promised date: ${fmtDate(d.promised)}'),
                      Text('Added: ${fmtDate(d.created)}'),
                      if (d.note.isNotEmpty) ...[const SizedBox(height: 6), Text(d.note)],
                      const SizedBox(height: 10),
                      dueChip(d),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.chat, color: whatsappGreen),
                      label: const Text('Remind'),
                      onPressed: d.isOpen ? () => sendDueMessage(context, d) : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Add payment'),
                      onPressed: d.isOpen ? () => showPaymentSheet(context, d) : null,
                    ),
                  ),
                ],
              ),
              const SectionTitle('Payments'),
              if (data.payments.isEmpty) const Text('No payment yet.'),
              for (final p in data.payments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.check_circle_outline, color: Colors.green),
                  title: Text(money(p.amount)),
                  subtitle: Text([fmtDate(p.date), if (p.method.isNotEmpty) p.method].join(' · ')),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirm(context, 'Delete payment?', 'Delete ${money(p.amount)}?')) {
                        await DB.deletePayment(p.id!);
                        dataChanged();
                      }
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
