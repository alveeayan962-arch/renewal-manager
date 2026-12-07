import 'package:flutter/material.dart';

import '../cloud.dart';
import '../config.dart';
import 'settings.dart';

/// First screen, like Google Keep: continue with a Google account so the data
/// is kept in that account and comes back on any phone.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool working = false;

  Future<void> _google() async {
    setState(() => working = true);
    final ok = await googleSignInFlow(context);
    if (!mounted) return;
    setState(() => working = false);
    if (ok) widget.onDone();
  }

  Future<void> _skip() async {
    cfg.loginSkipped = true;
    await cfg.save();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
          child: Column(
            children: [
              const Spacer(),
              Icon(Icons.autorenew, size: 72, color: scheme.primary),
              const SizedBox(height: 16),
              Text('Renewals', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              const Text(
                'Sign in to keep your customers, accounts and dues safe in your Google account. '
                'Change or lose your phone? Sign in again and everything comes back.',
                textAlign: TextAlign.center,
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  icon: working
                      ? const SizedBox(
                          width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.account_circle_outlined),
                  label: const Text('Continue with Google', style: TextStyle(fontSize: 16)),
                  onPressed: working || !Cloud.ready ? null : _google,
                ),
              ),
              if (!Cloud.ready && Cloud.lastError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(Cloud.lastError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
              const SizedBox(height: 8),
              TextButton(onPressed: working ? null : _skip, child: const Text('Use without an account')),
            ],
          ),
        ),
      ),
    );
  }
}
