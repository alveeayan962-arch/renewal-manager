import 'package:flutter/material.dart';

import '../widgets.dart';

class _Step {
  const _Step(this.icon, this.title, this.lines);
  final IconData icon;
  final String title;
  final List<String> lines;
}

const List<_Step> _steps = [
  _Step(Icons.today_outlined, 'Today tab – what to do now', [
    'Shows only today: who ends today, who is using extra days, and money to collect today.',
    'Upcoming renewals are in the Renewals tab (soonest first).',
    'Green chat button = WhatsApp opens with the message ready. You only press Send.',
    'Customer paid again? Tap ✅ Renewed. The new end date is set for you (Undo is shown).',
    'Customer will not continue? Tap ❌ Not renewing. They move to Old customers.',
  ]),
  _Step(Icons.add_circle_outline, 'Add a note – tap Add', [
    'Renewal note: pick the customer from contacts (or type), tap the product, account and profile.',
    'Tap how long (1 month...). The end date is set for you. Tap Save.',
    'Due note: who, how much, for what, and when they will pay.',
  ]),
  _Step(Icons.autorenew, 'Renewals tab', [
    'All renewal notes, soonest end date first. Search by name, number or product.',
    'Old customers: people who did not renew. Tap ⋮ → Renew again any time.',
    'Tap any note to see all details and copy login/password.',
  ]),
  _Step(Icons.payments_outlined, 'Due tab', [
    'Who owes you money and how much.',
    'Green chat button sends a payment message. When they pay: ⋮ → Add payment.',
  ]),
  _Step(Icons.manage_accounts_outlined, 'Accounts tab', [
    'Two parts at the top: Shared and Personal.',
    'Shared: your Netflix, ChatGPT... accounts with every profile and who is in it.',
    'Personal: subscriptions made on the customer\'s own email, grouped by product.',
    'Add user to a profile straight from the account.',
    'Set your account end date – you get reminded before it ends.',
  ]),
  _Step(Icons.alarm, 'Daily reminder', [
    'Once a day: one notification with the full list, then one alarm.',
    'The alarm rings until you open the app or tap Stop.',
    'Settings → change times and sounds. Settings → Products → set usual length and price.',
  ]),
];

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('How to use')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          for (final s in _steps)
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(s.icon, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(s.title,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < s.lines.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${i + 1}.  ', style: const TextStyle(fontWeight: FontWeight.bold)),
                            Expanded(child: Text(s.lines[i])),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          const SectionTitle('Colors'),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatusChip('Green = OK', Colors.green),
              StatusChip('Orange = soon', Colors.orange),
              StatusChip('Red = expired / late', Colors.red),
            ],
          ),
        ],
      ),
    );
  }
}
