import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../utils.dart';
import '../widgets.dart';

class _HomeData {
  _HomeData(this.subs, this.dues, this.accounts);
  final List<Sub> subs;
  final List<Due> dues;
  final List<Account> accounts;
}

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  Future<_HomeData> _load() async =>
      _HomeData(await DB.subs(active: true), await DB.dues(), await DB.accounts());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Renewals'), actions: [settingsButton(context)]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddMenu(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: DataView<_HomeData>(load: _load, builder: _body),
    );
  }

  Widget _body(BuildContext context, _HomeData d) {
    List<Sub> where(bool Function(int days) test) =>
        d.subs.where((s) => test(daysLeft(s.expiry))).toList();
    final expired = where((n) => n < 0);
    final todayList = where((n) => n == 0);
    final tomorrow = where((n) => n == 1);
    final week = where((n) => n >= 2 && n <= 7);
    final duesNow =
        d.dues.where((x) => x.isOpen && x.promised != null && daysLeft(x.promised!) <= 0).toList();
    final toCollect = d.dues.fold<double>(0, (a, x) => a + (x.isOpen ? x.remaining : 0));
    final accSoon = d.accounts
        .where((a) => a.expiry != null && daysLeft(a.expiry!) <= cfg.accountRemindDays)
        .toList();
    final nothing = expired.isEmpty &&
        todayList.isEmpty &&
        tomorrow.isEmpty &&
        week.isEmpty &&
        duesNow.isEmpty &&
        accSoon.isEmpty;

    List<Widget> section(String title, List<Sub> list) =>
        list.isEmpty ? <Widget>[] : [SectionTitle(title, count: list.length), for (final s in list) SubTile(s)];

    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _Stat('Expired', '${expired.length}', Colors.red)),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat('Expires today', '${todayList.length}', Colors.orange)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _Stat('Next 7 days', '${tomorrow.length + week.length}', Colors.blue)),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat('To collect', money(toCollect), Colors.purple)),
                ],
              ),
            ],
          ),
        ),
        if (nothing)
          const EmptyView('All clear! Nothing expires in the next 7 days.',
              icon: Icons.check_circle_outline),
        ...section('Expired – not renewed yet', expired),
        ...section('Expires today', todayList),
        ...section('Expires tomorrow', tomorrow),
        ...section('Next 7 days', week),
        if (duesNow.isNotEmpty) ...[
          SectionTitle('Money to collect', count: duesNow.length),
          for (final x in duesNow) DueTile(x),
        ],
        if (accSoon.isNotEmpty) ...[
          SectionTitle('My accounts to renew', count: accSoon.length),
          for (final a in accSoon) AccountTile(a),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
