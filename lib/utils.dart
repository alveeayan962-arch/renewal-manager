import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime today() => dateOnly(DateTime.now());

String two(int n) => n.toString().padLeft(2, '0');
String toIso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

DateTime? parseIso(Object? v) {
  if (v == null) return null;
  final s = v.toString();
  if (s.isEmpty) return null;
  final d = DateTime.tryParse(s);
  return d == null ? null : dateOnly(d);
}

const List<String> _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

String fmtDateLong(DateTime? d) => d == null ? '-' : '${d.day} ${_monthsLong[d.month - 1]} ${d.year}';

String fmtDate(DateTime? d) => d == null ? '-' : '${d.day} ${_months[d.month - 1]} ${d.year}';

String fmtTime(int h, int m) {
  final hh = h % 12 == 0 ? 12 : h % 12;
  return '$hh:${two(m)} ${h < 12 ? 'AM' : 'PM'}';
}

/// Whole days from [from] to [to] (calendar days, ignores time of day).
int daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;

int daysLeft(DateTime d) => daysBetween(DateTime.now(), d);

String money(double v) {
  final r = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
  return '${cfg.currency}$r';
}

String numText(double v) {
  if (v == 0) return '';
  return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

double parseNum(String s) => double.tryParse(s.trim()) ?? 0;

String expiryText(int days) {
  if (days < -1) return 'Ended · using ${-days} extra days';
  if (days == -1) return 'Ended · using 1 extra day';
  if (days == 0) return 'Expires today';
  if (days == 1) return 'Expires tomorrow';
  return '$days days left';
}

String whenText(int daysBefore) {
  if (daysBefore == 0) return 'Expires today';
  if (daysBefore == 1) return 'Expires tomorrow';
  return 'Expires in $daysBefore days';
}

String dueText(int days) {
  if (days < -1) return 'Late ${-days} days';
  if (days == -1) return 'Late 1 day';
  if (days == 0) return 'Pay today';
  if (days == 1) return 'Pay tomorrow';
  return 'Pay in $days days';
}

Color expiryColor(int days) {
  if (days < 0) return Colors.red;
  if (days <= 3) return Colors.orange;
  return Colors.green;
}

final RegExp _durationRe =
    RegExp(r'^\s*(\d+)\s*(day|days|week|weeks|month|months|year|years)\s*$', caseSensitive: false);

bool isValidDuration(String label) => _durationRe.hasMatch(label);

/// Adds a duration label like "1 month", "15 days", "1 year" to [from].
DateTime? applyDuration(DateTime from, String label) {
  final m = _durationRe.firstMatch(label);
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  final unit = m.group(2)!.toLowerCase();
  if (unit.startsWith('day')) return DateTime(from.year, from.month, from.day + n);
  if (unit.startsWith('week')) return DateTime(from.year, from.month, from.day + 7 * n);
  final months = unit.startsWith('year') ? n * 12 : n;
  final lastDay = DateTime(from.year, from.month + months + 1, 0).day;
  return DateTime(from.year, from.month + months, from.day > lastDay ? lastDay : from.day);
}

String normalizePhone(String p) {
  var d = p.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.length == 11 && d.startsWith('01')) d = '88$d';
  if (d.length == 10 && d.startsWith('1')) d = '880$d';
  return d;
}

String fillTemplate(String template, Map<String, String> values) {
  var out = template;
  values.forEach((k, v) {
    out = out.replaceAll('{$k}', v);
  });
  return out;
}

void toast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  final ctrl = m.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
  Future<void>.delayed(const Duration(seconds: 3), () {
    try {
      ctrl.close();
    } catch (_) {}
  });
}

Future<void> copyText(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, '$what copied');
}

/// Opens WhatsApp with the message already typed. The user presses Send.
/// Uses the official wa.me link, so there is no risk to the WhatsApp number.
Future<void> openWhatsApp(BuildContext context, String phone, String text) async {
  final number = normalizePhone(phone);
  final uri = Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) toast(context, 'Could not open WhatsApp');
}

Future<void> callPhone(BuildContext context, String phone) async {
  try {
    await launchUrl(Uri(scheme: 'tel', path: phone));
  } catch (_) {
    if (context.mounted) toast(context, 'Could not open the phone app');
  }
}

Future<bool> confirm(BuildContext context, String title, String message,
    {String yes = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return r ?? false;
}

Future<DateTime?> pickDate(BuildContext context, DateTime? initial) async {
  final d = await showDatePicker(
    context: context,
    initialDate: initial ?? today(),
    firstDate: DateTime(2015),
    lastDate: DateTime(2100),
  );
  return d == null ? null : dateOnly(d);
}

Future<String?> askText(BuildContext context, String title,
    {String initial = '', String hint = '', bool number = false, int maxLines = 1}) async {
  final ctrl = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: maxLines,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Save')),
      ],
    ),
  );
  return r;
}


const MethodChannel _contacts = MethodChannel('renewals/contacts');

/// Opens the phone's contact list. No contacts permission is needed:
/// Android gives access only to the one contact you pick.
Future<({String name, String phone})?> pickContact(BuildContext context) async {
  try {
    final r = await _contacts.invokeMapMethod<String, Object?>('pick');
    if (r == null) return null;
    return (name: (r['name'] ?? '').toString(), phone: (r['phone'] ?? '').toString());
  } catch (e) {
    if (context.mounted) toast(context, 'Could not open contacts');
    return null;
  }
}
