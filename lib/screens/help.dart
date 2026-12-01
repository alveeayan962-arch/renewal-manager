import 'package:flutter/material.dart';

import '../widgets.dart';

class _Step {
  const _Step(this.icon, this.title, this.lines);
  final IconData icon;
  final String title;
  final List<String> lines;
}

const List<_Step> _steps = [
  _Step(Icons.bolt, 'Fastest way – Quick add', [
    'On Home tap the blue "Quick add" button.',
    'Write the customer name (old customers show up – tap to choose).',
    'Tap the product, Shared or Personal, the account and profile.',
    'Tap how long (1 month...). The end date is set for you. Tap Save.',
    'Tap any customer in a list to see all details.',
  ]),
  _Step(Icons.manage_accounts_outlined, 'Step 1 – Add your shared account', [
    'Go to the Accounts tab (bottom).',
    'Tap the + button.',
    'Choose the service (Netflix, ChatGPT...), write the email and password.',
    'Write how many profiles it has and how many people per profile. Tap Save.',
  ]),
  _Step(Icons.person_add_alt_1_outlined, 'Step 2 – Add a customer to a profile', [
    'Open the account. Under a profile tap "Add user to Profile 1".',
    'Tap "Choose customer" → "New customer". Write name and WhatsApp number. Save.',
    'Tap how long they bought (1 month, 3 months...). The end date is set for you.',
    'Write the price. If they will pay later, choose "Not paid" and the date. Tap Save.',
    'No shared account? Use Home → Add → New sale.',
  ]),
  _Step(Icons.home_outlined, 'Step 3 – Every day, open Home', [
    'Home shows who expires today, tomorrow and in the next 7 days.',
    'Green chat button = WhatsApp opens with the message ready. You only press Send.',
    'Customer paid again? Tap ⋮ → Renewed.',
    'Customer will not continue? Tap ⋮ → Stop.',
  ]),
  _Step(Icons.payments_outlined, 'Step 4 – Money to collect (baki)', [
    'The Dues tab shows who owes you money and how much.',
    'When they pay, tap ⋮ → Add payment. Part payments are OK.',
    'The app reminds you on the date they promised, until they pay.',
  ]),
  _Step(Icons.notifications_active_outlined, 'Step 5 – Reminders', [
    'The app rings even when it is closed.',
    'Settings → Reminder sound: choose from 14 sounds.',
    'Settings → change the days and time of reminders.',
    'Do the Phone setup guide once, or your phone may block reminders.',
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
