import 'package:flutter/material.dart';

import 'config.dart';
import 'notify.dart';
import 'screens/accounts.dart';
import 'screens/customers.dart';
import 'screens/dues.dart';
import 'screens/home.dart';
import 'screens/lock.dart';
import 'screens/settings.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await cfg.load();
  await Notifier.init();
  runApp(const RenewalApp());
  // Keep the next 30 days of reminders planned.
  Notifier.rescheduleAll();
}

ThemeData _theme(Brightness b) => ThemeData(
      useMaterial3: true,
      brightness: b,
      colorSchemeSeed: const Color(0xFF2563EB),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    );

class RenewalApp extends StatelessWidget {
  const RenewalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: themeVersion,
      builder: (context, _, __) => MaterialApp(
        title: 'Renewals',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: switch (cfg.themeMode) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        home: const Shell(),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  bool locked = cfg.pin.isNotEmpty;
  DateTime? pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstRun());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _firstRun() async {
    await Notifier.askPermissions();
    if (cfg.setupShown || !mounted) return;
    cfg.setupShown = true;
    await cfg.save();
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Welcome!'),
        content: const Text(
            'To get reminders on time with sound, your phone needs a quick one-time setup. Open the guide now?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Later')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Open guide')),
        ],
      ),
    );
    if (go == true && mounted) push<void>(context, const SetupGuidePage());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final p = pausedAt;
      if (cfg.pin.isNotEmpty && p != null && DateTime.now().difference(p).inSeconds > 60) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        setState(() => locked = true);
      }
      Notifier.rescheduleAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (locked) return LockScreen(onUnlock: () => setState(() => locked = false));
    return Scaffold(
      body: IndexedStack(
        index: tab,
        children: const [HomeTab(), CustomersTab(), AccountsTab(), DuesTab()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Customers'),
          NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              selectedIcon: Icon(Icons.manage_accounts),
              label: 'Accounts'),
          NavigationDestination(
              icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: 'Dues'),
        ],
      ),
    );
  }
}
