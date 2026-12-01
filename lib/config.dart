import 'dart:convert';

import 'db.dart';

const String defaultRenewTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} সাবস্ক্রিপশনের মেয়াদ {date} তারিখে শেষ হবে। রিনিউ করতে চাইলে জানাবেন।\nরিনিউ মূল্য: {price}\nধন্যবাদ।';
const String defaultDueTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} বাবদ {amount} পেমেন্ট বাকি আছে। সুবিধামতো পেমেন্ট করে দিলে কৃতজ্ঞ থাকব।\nধন্যবাদ।';
const String defaultAccountTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} অ্যাকাউন্টের নতুন তথ্য:\nEmail: {login}\nPassword: {password}\nProfile: {profile}\nধন্যবাদ।';

/// All user-customizable settings. Stored as one JSON value in the database.
class AppSettings {
  List<int> reminderDays = [2, 1, 0];
  int remindHour = 10;
  int remindMinute = 0;
  bool perItemAlerts = true;

  bool summaryOn = true;
  int summaryHour = 10;
  int summaryMinute = 0;

  bool dueAlerts = true;
  int dueRepeatDays = 2;

  int accountRemindDays = 3;

  bool loudSound = true;
  bool insistent = false;

  List<String> products = [
    'Netflix',
    'Amazon Prime',
    'ChatGPT Plus',
    'Claude Pro',
    'Perplexity Pro',
    'Gamma Pro',
    'Office 365',
    'QuillBot',
    'Canva Pro',
    'YouTube Premium',
  ];
  List<String> durations = ['7 days', '1 month', '2 months', '3 months', '6 months', '1 year'];
  List<String> methods = ['bKash', 'Nagad', 'Rocket', 'Cash', 'Bank'];
  List<String> tags = ['Regular', 'VIP', 'New', 'Late payer'];

  String tplRenew = defaultRenewTpl;
  String tplDue = defaultDueTpl;
  String tplAccount = defaultAccountTpl;

  String pin = '';
  String currency = '৳';
  bool setupShown = false;

  Map<String, Object?> toJson() => {
        'reminderDays': reminderDays,
        'remindHour': remindHour,
        'remindMinute': remindMinute,
        'perItemAlerts': perItemAlerts,
        'summaryOn': summaryOn,
        'summaryHour': summaryHour,
        'summaryMinute': summaryMinute,
        'dueAlerts': dueAlerts,
        'dueRepeatDays': dueRepeatDays,
        'accountRemindDays': accountRemindDays,
        'loudSound': loudSound,
        'insistent': insistent,
        'products': products,
        'durations': durations,
        'methods': methods,
        'tags': tags,
        'tplRenew': tplRenew,
        'tplDue': tplDue,
        'tplAccount': tplAccount,
        'pin': pin,
        'currency': currency,
        'setupShown': setupShown,
      };

  void _fromJson(Map<String, dynamic> j) {
    List<String> strs(String k, List<String> d) =>
        j[k] is List ? (j[k] as List).map((e) => e.toString()).toList() : d;
    int intv(String k, int d) => j[k] is int ? j[k] as int : d;
    bool boolv(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    String strv(String k, String d) => j[k] is String ? j[k] as String : d;

    if (j['reminderDays'] is List) {
      reminderDays = (j['reminderDays'] as List).whereType<int>().toList();
    }
    remindHour = intv('remindHour', remindHour);
    remindMinute = intv('remindMinute', remindMinute);
    perItemAlerts = boolv('perItemAlerts', perItemAlerts);
    summaryOn = boolv('summaryOn', summaryOn);
    summaryHour = intv('summaryHour', summaryHour);
    summaryMinute = intv('summaryMinute', summaryMinute);
    dueAlerts = boolv('dueAlerts', dueAlerts);
    dueRepeatDays = intv('dueRepeatDays', dueRepeatDays);
    accountRemindDays = intv('accountRemindDays', accountRemindDays);
    loudSound = boolv('loudSound', loudSound);
    insistent = boolv('insistent', insistent);
    products = strs('products', products);
    durations = strs('durations', durations);
    methods = strs('methods', methods);
    tags = strs('tags', tags);
    tplRenew = strv('tplRenew', tplRenew);
    tplDue = strv('tplDue', tplDue);
    tplAccount = strv('tplAccount', tplAccount);
    pin = strv('pin', pin);
    currency = strv('currency', currency);
    setupShown = boolv('setupShown', setupShown);
  }

  Future<void> load() async {
    final raw = await DB.getSetting('app');
    if (raw == null) return;
    try {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Keep defaults if the stored value is broken.
    }
  }

  Future<void> save() async {
    await DB.setSetting('app', jsonEncode(toJson()));
  }
}

final AppSettings cfg = AppSettings();
