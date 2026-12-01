import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../utils.dart';
import '../forms.dart';
import '../widgets.dart';
import 'help.dart';
import 'quick.dart';
import 'settings.dart';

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
      appBar: AppBar(title: const Text('Renewals'), actions: [
        IconButton(
          tooltip: 'How to use',
          icon: const Icon(Icons.help_outline),
          onPressed: () => push<void>(context, const HelpPage()),
        ),
        settingsButton(context),
      ]),
      floatingActionButton: GestureDetector(
        onLongPress: () => showAddMenu(context),
        child: FloatingActionButton.extended(
          onPressed: () => push<void>(context, const QuickAddPage()),
          icon: const Icon(Icons.bolt),
          label: const Text('Quick add'),
        ),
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
    final later = where((n) => n > 7);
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
        if (d.subs.isEmpty && d.accounts.isEmpty)
          const _GettingStarted()
        else if (nothing)
          const EmptyView('All clear! Nothing expires in the next 7 days.\nTap Quick add to save a new sale.',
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
        ...section('Later', later),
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


class _GettingStarted extends StatelessWidget {
  const _GettingStarted();

  @override
  Widget build(BuildContext context) {
    Widget step(int n, String title, String sub, VoidCallback onTap) => Card(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: ListTile(
            leading: CircleAvatar(child: Text('$n')),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Start here'),
        step(1, 'Set up your phone', 'So reminders ring with sound',
            () => push<void>(context, const SetupGuidePage())),
        step(2, 'Add a shared account', 'Netflix, ChatGPT, QuillBot...',
            () => push<void>(context, const AccountForm())),
        step(3, 'Quick add a sale', 'Who bought what, until when – in a few taps',
            () => push<void>(context, const QuickAddPage())),
        step(4, 'Read the short guide', 'How to use the app in 5 steps',
            () => push<void>(context, const HelpPage())),
      ],
    );
  }
}
