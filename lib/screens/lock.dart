import 'package:flutter/material.dart';

import '../config.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlock});

  final VoidCallback onUnlock;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String entered = '';
  bool wrong = false;

  void _tap(String d) {
    setState(() {
      wrong = false;
      entered += d;
    });
    if (entered == cfg.pin) {
      widget.onUnlock();
    } else if (entered.length >= cfg.pin.length) {
      setState(() {
        wrong = true;
        entered = '';
      });
    }
  }

  void _back() {
    if (entered.isEmpty) return;
    setState(() => entered = entered.substring(0, entered.length - 1));
  }

  Widget _key(String label, {VoidCallback? onTap, IconData? icon}) {
    return SizedBox(
      width: 76,
      height: 76,
      child: onTap == null
          ? null
          : TextButton(
              style: TextButton.styleFrom(shape: const CircleBorder()),
              onPressed: onTap,
              child: icon != null ? Icon(icon, size: 28) : Text(label, style: const TextStyle(fontSize: 28)),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 48, color: scheme.primary),
                const SizedBox(height: 12),
                Text(wrong ? 'Wrong PIN, try again' : 'Enter PIN',
                    style: TextStyle(fontSize: 18, color: wrong ? Colors.red : null)),
                const SizedBox(height: 20),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < cfg.pin.length; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < entered.length ? scheme.primary : scheme.outlineVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 28),
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (final k in row) _key(k, onTap: () => _tap(k))],
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _key(''),
                    _key('0', onTap: () => _tap('0')),
                    _key('', icon: Icons.backspace_outlined, onTap: _back),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
