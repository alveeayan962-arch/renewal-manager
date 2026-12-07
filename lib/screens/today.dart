import 'package:flutter/material.dart';

import '../config.dart';
import '../db.dart';
import '../forms.dart';
import '../utils.dart';
import '../widgets.dart';
import 'help.dart';
import 'quick.dart';
import 'settings.dart';

class _TodayData {
  _TodayData(this.subs, this.dues, this.accounts);
  final List<Sub> subs;
  final List<Due> dues;
  final List<Account> accounts;
}

/// Only what needs attention now.
class TodayTab extends StatelessWidget {
  const TodayTab({super.key});

  Future<_TodayData> _load() async =>
      _TodayData(await DB.subs(active: true), await DB.dues(), await DB.accounts());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Today'), actions: [
        IconButton(
          tooltip: 'How to use',
          icon: const Icon(Icons.help_outline),
          onPressed: () => push<void>(context, const HelpPage()),
        ),
        settingsButton(context),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddMenu(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: DataView<_TodayData>(load: _load, builder: _body),
    );
  }

  Widget _body(BuildContext context, _TodayData d) {
    List<Sub> where(bool Function(int days) test) => d.subs.where((s) => test(daysLeft(s.expiry))).toList();
    final extra = where((n) => n < 0);
    final todayList = where((n) => n == 0);
    final tomorrow = where((n) => n == 1);
    final soon = where((n) => n >= 2 && n <= 7);
    final duesNow = d.dues.where((x) => x.isOpen && x.promised != null && daysLeft(x.promised!) <= 0).toList();
    final toCollect = d.dues.fold<double>(0, (a, x) => a + (x.isOpen ? x.remaining : 0));
    final accSoon = d.accounts
        .where((a) => a.expiry != null && daysLeft(a.expiry!) <= cfg.accountRemindDays)
        .toList();
    final nothing = extra.isEmpty &&
        todayList.isEmpty &&
        tomorrow.isEmpty &&
        soon.isEmpty &&
        duesNow.isEmpty &&
        accSoon.isEmpty;

    List<Widget> section(String title, List<Sub> list, {Color? color}) => list.isEmpty
        ? <Widget>[]
        : [SectionTitle(title, count: list.length, color: color), for (final s in list) SubTile(s)];

    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(child: _Stat('Extra days', '${extra.length}', Colors.red)),
              const SizedBox(width: 8),
              Expanded(child: _Stat('Ends today', '${todayList.length}', Colors.orange)),
              const SizedBox(width: 8),
              Expanded(child: _Stat('To collect', money(toCollect), Colors.purple)),
            ],
          ),
        ),
        if (d.subs.isEmpty && d.accounts.isEmpty)
          const _GettingStarted()
        else if (nothing)
          const EmptyView('All clear! Nothing to do in the next 7 days.\nTap Add to save a new note.',
              icon: Icons.check_circle_outline),
        ...section('Using extra days – renew or remove', extra, color: Colors.red),
        ...section('Ends today', todayList, color: Colors.orange),
        if (duesNow.isNotEmpty) ...[
          SectionTitle('Collect money today', count: duesNow.length, color: Colors.purple),
          for (final x in duesNow) DueTile(x),
        ],
        ...section('Ends tomorrow', tomorrow),
        ...section('Next 7 days', soon),
        if (accSoon.isNotEmpty) ...[
          SectionTitle('My accounts ending soon', count: accSoon.length),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(color: color, fontWeight: FontWeight.bold)),
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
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
        step(1, 'Set up your phone', 'So the alarm and reminder always ring',
            () => push<void>(context, const SetupGuidePage())),
        step(2, 'Check your products', 'Set usual length and price once',
            () => push<void>(context, const ProductsPage())),
        step(3, 'Add a shared account', 'Netflix, ChatGPT... with profiles',
            () => push<void>(context, const AccountForm())),
        step(4, 'Add a renewal note', 'Who bought what, until when',
            () => push<void>(context, const RenewalNotePage())),
      ],
    );
  }
}
