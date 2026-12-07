import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'db.dart';

/// Personal and family subscriptions: detailed message.
const String defaultRenewTpl = '''আসসালামু আলাইকুম, {name}!

আপনার {product} সাবস্ক্রিপশনের মেয়াদ {date} তারিখে {when}।

{details}

রিনিউ করতে চাইলে দয়া করে আমাদের জানাবেন।
ধন্যবাদ ❤️''';

/// Shared subscriptions (profiles / shared login): short message.
const String defaultRenewSharedTpl = '''আসসালামু আলাইকুম, {name}!

আপনার {product} সাবস্ক্রিপশনের মেয়াদ {date} তারিখে {when}। রিনিউ করতে চাইলে দয়া করে জানাবেন।

{details}

ধন্যবাদ ❤️''';

const String defaultDueTpl = '''আসসালামু আলাইকুম, {name}!

আপনার {product} বাবদ {amount} পেমেন্ট বাকি রয়েছে।
{mails}

দয়া করে সুবিধামতো পেমেন্টটি পরিশোধ করে আমাদের জানাবেন।
ধন্যবাদ ❤️''';

const String _v11RenewTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} সাবস্ক্রিপশনের মেয়াদ {date} তারিখে শেষ হবে। রিনিউ করতে চাইলে জানাবেন।\nধন্যবাদ।';
const String _v11DueTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} বাবদ {amount} পেমেন্ট বাকি রয়েছে। দয়া করে পেমেন্টটি পরিশোধ করুন।\nধন্যবাদ।';
const String defaultAccountTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} অ্যাকাউন্টের নতুন তথ্য:\nEmail: {login}\nPassword: {password}\nProfile: {profile}\nধন্যবাদ।';

const String _oldRenewTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} সাবস্ক্রিপশনের মেয়াদ {date} তারিখে শেষ হবে। রিনিউ করতে চাইলে জানাবেন।\nরিনিউ মূল্য: {price}\nধন্যবাদ।';
const String _oldDueTpl =
    'আসসালামু আলাইকুম {name},\nআপনার {product} বাবদ {amount} পেমেন্ট বাকি আছে। সুবিধামতো পেমেন্ট করে দিলে কৃতজ্ঞ থাকব।\nধন্যবাদ।';

/// Built-in modern tones. Files: android/app/src/main/res/raw (notification)
/// and assets/sounds (alarm).
const Map<String, String> soundNames = {
  'snd_aurora': 'Aurora',
  'snd_glass': 'Glass',
  'snd_pulse': 'Pulse',
  'snd_bloom': 'Bloom',
  'snd_echo': 'Echo',
  'snd_breeze': 'Breeze',
  'snd_neon': 'Neon',
  'snd_ripple': 'Ripple',
  'snd_halo': 'Halo',
  'snd_pop': 'Pop',
  'snd_sparkle': 'Sparkle',
  'snd_wave': 'Wave',
  'snd_zen': 'Zen',
  'snd_rise': 'Rise',
  'default': 'Phone default',
};

/// Rebuilds the app when the theme changes.
final ValueNotifier<int> themeVersion = ValueNotifier<int>(0);

const String defaultLoginTpl = '''আসসালামু আলাইকুম {name},
আপনার {product} অ্যাকাউন্টের তথ্য:

Mail: {login}
Password: {password}
Profile: {profile}
PIN: {pin}
মেয়াদ: {date} পর্যন্ত

📌 ব্যবহারের নির্দেশনা:
▪ শুধুমাত্র ১টি নির্ধারিত ডিভাইসে লগইন করবেন।
▪ প্রোফাইলের নাম ও PIN পরিবর্তন করবেন না।
▪ সাবস্ক্রিপশন-সংক্রান্ত কোনো তথ্য পরিবর্তন করবেন না।
▪ কোনো সমস্যা হলে স্ক্রিনশটসহ আমাদের মেসেজ দিন।''';

const String defaultFamilyTpl = '''আসসালামু আলাইকুম {name},
আপনার {product} যুক্ত করা হয়েছে: {email}
মেয়াদ: {date} পর্যন্ত
আপনার ইমেইলে আসা Family invitation টি Accept করুন। কোনো সমস্যা হলে আমাদের জানাবেন।''';

/// Default values for one digital product, so notes fill themselves in.
class ProductInfo {
  ProductInfo({
    required this.name,
    this.type = 'shared',
    this.duration = '1 month',
    this.price = 0,
    this.profiles = 5,
    this.perProfile = 2,
    this.style = 'profiles',
    this.loginTpl = '',
    bool? hasStorage,
  }) : hasStorage = hasStorage ?? RegExp(r'storage|google one|drive', caseSensitive: false).hasMatch(name);

  String name;
  String type; // shared | personal
  String duration;
  double price;
  int profiles;
  int perProfile;
  String style; // profiles | family | login
  String loginTpl; // empty = default
  bool hasStorage; // show GB per mail (Google storage)

  String get loginMessage =>
      loginTpl.isNotEmpty ? loginTpl : (style == 'family' ? defaultFamilyTpl : defaultLoginTpl);

  Map<String, Object?> toJson() => {
        'name': name,
        'type': type,
        'duration': duration,
        'price': price,
        'profiles': profiles,
        'perProfile': perProfile,
        'style': style,
        'loginTpl': loginTpl,
        'hasStorage': hasStorage,
      };

  static ProductInfo fromJson(Object? j) {
    if (j is String) return ProductInfo(name: j);
    final m = j is Map ? j : const <String, Object?>{};
    return ProductInfo(
      name: (m['name'] ?? '').toString(),
      type: m['type'] == 'personal' ? 'personal' : 'shared',
      duration: (m['duration'] ?? '1 month').toString(),
      price: m['price'] is num ? (m['price'] as num).toDouble() : 0,
      profiles: m['profiles'] is int ? m['profiles'] as int : 5,
      perProfile: m['perProfile'] is int ? m['perProfile'] as int : 2,
      style: const ['profiles', 'family', 'login'].contains(m['style'])
          ? m['style'] as String
          : ((m['profiles'] is int && (m['profiles'] as int) == 0) ? 'login' : 'profiles'),
      loginTpl: (m['loginTpl'] ?? '').toString(),
      hasStorage: m['hasStorage'] is bool ? m['hasStorage'] as bool : null,
    );
  }
}

List<ProductInfo> _defaultProducts() => [
      ProductInfo(name: 'Netflix', profiles: 5, perProfile: 3),
      ProductInfo(name: 'Amazon Prime', profiles: 6, perProfile: 2),
      ProductInfo(
          name: 'Google One Storage', style: 'family', profiles: 0, perProfile: 5, duration: '6 months'),
      ProductInfo(name: 'YouTube Premium', type: 'personal', style: 'family', profiles: 0, perProfile: 5),
      ProductInfo(name: 'ChatGPT Plus', style: 'login', profiles: 0, perProfile: 3),
      ProductInfo(name: 'Claude Pro', type: 'personal', style: 'login', profiles: 0),
      ProductInfo(name: 'Perplexity Pro', type: 'personal', style: 'login', profiles: 0),
      ProductInfo(name: 'Gamma Pro', type: 'personal', style: 'login', profiles: 0),
      ProductInfo(name: 'Canva Pro', type: 'personal', style: 'login', profiles: 0),
      ProductInfo(name: 'QuillBot', style: 'login', profiles: 0, perProfile: 3),
      ProductInfo(name: 'Office 365', type: 'personal', style: 'login', profiles: 0),
    ];

/// All user-customizable settings. Stored as one JSON value in the database.
class AppSettings {
  /// Which customers go into the daily reminder: 0 = expires today, 1 = tomorrow...
  List<int> reminderDays = [2, 1, 0];

  bool notifOn = true;
  int notifHour = 10;
  int notifMinute = 0;
  String notifSound = 'snd_aurora';

  bool alarmOn = true;
  int alarmHour = 10;
  int alarmMinute = 10;
  String alarmSound = 'snd_rise';

  int accountRemindDays = 3;

  String themeMode = 'system';

  List<ProductInfo> productInfos = _defaultProducts();
  List<String> durations = ['7 days', '15 days', '1 month', '2 months', '3 months', '6 months', '1 year'];
  List<String> methods = ['bKash', 'Nagad', 'Rocket', 'Cash', 'Bank'];
  List<String> tags = ['Regular', 'VIP', 'New', 'Late payer'];

  String tplRenew = defaultRenewTpl;
  String tplRenewShared = defaultRenewSharedTpl;
  String tplDue = defaultDueTpl;
  String tplAccount = defaultAccountTpl;

  String pin = '';
  String currency = '৳';
  bool setupShown = false;
  bool loginSkipped = false;

  List<String> get products => productInfos.map((p) => p.name).toList();

  ProductInfo? product(String name) {
    final n = name.trim().toLowerCase();
    for (final p in productInfos) {
      if (p.name.toLowerCase() == n) return p;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'v': 3,
        'reminderDays': reminderDays,
        'notifOn': notifOn,
        'notifHour': notifHour,
        'notifMinute': notifMinute,
        'notifSound': notifSound,
        'alarmOn': alarmOn,
        'alarmHour': alarmHour,
        'alarmMinute': alarmMinute,
        'alarmSound': alarmSound,
        'accountRemindDays': accountRemindDays,
        'themeMode': themeMode,
        'productInfos': productInfos.map((p) => p.toJson()).toList(),
        'durations': durations,
        'methods': methods,
        'tags': tags,
        'tplRenew': tplRenew,
        'tplRenewShared': tplRenewShared,
        'tplDue': tplDue,
        'tplAccount': tplAccount,
        'pin': pin,
        'currency': currency,
        'setupShown': setupShown,
        'loginSkipped': loginSkipped,
      };

  void _fromJson(Map<String, dynamic> j) {
    List<String> strs(String k, List<String> d) =>
        j[k] is List ? (j[k] as List).map((e) => e.toString()).toList() : d;
    int intv(String k, int d) => j[k] is int ? j[k] as int : d;
    bool boolv(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    String strv(String k, String d) => j[k] is String ? j[k] as String : d;
    String snd(String k, String d) {
      final v = strv(k, d);
      return soundNames.containsKey(v) ? v : d;
    }

    if (j['reminderDays'] is List) {
      reminderDays = (j['reminderDays'] as List).whereType<int>().toList();
    }
    // Older versions used summaryOn/summaryHour.
    notifOn = boolv('notifOn', boolv('summaryOn', notifOn));
    notifHour = intv('notifHour', intv('summaryHour', notifHour));
    notifMinute = intv('notifMinute', intv('summaryMinute', notifMinute));
    notifSound = snd('notifSound', notifSound);
    alarmOn = boolv('alarmOn', alarmOn);
    alarmHour = intv('alarmHour', alarmHour);
    alarmMinute = intv('alarmMinute', alarmMinute);
    alarmSound = snd('alarmSound', alarmSound);
    accountRemindDays = intv('accountRemindDays', accountRemindDays);
    themeMode = strv('themeMode', themeMode);
    if (j['productInfos'] is List) {
      productInfos = (j['productInfos'] as List)
          .map(ProductInfo.fromJson)
          .where((p) => p.name.isNotEmpty)
          .toList();
    } else if (j['products'] is List) {
      // Upgrade from v1.0: keep the user's product names, add defaults.
      final old = (j['products'] as List).map((e) => e.toString()).toList();
      final defs = _defaultProducts();
      productInfos = [
        for (final n in old)
          defs.firstWhere((d) => d.name.toLowerCase() == n.toLowerCase(),
              orElse: () => ProductInfo(name: n)),
      ];
    }
    durations = strs('durations', durations);
    if (!durations.contains('15 days') && j['v'] == null) {
      durations.insert(durations.isEmpty ? 0 : 1, '15 days');
    }
    methods = strs('methods', methods);
    tags = strs('tags', tags);
    tplRenew = strv('tplRenew', tplRenew);
    if (tplRenew == _oldRenewTpl || tplRenew == _v11RenewTpl) tplRenew = defaultRenewTpl;
    tplRenewShared = strv('tplRenewShared', tplRenewShared);
    if (strv('tplDue', '') == _v11DueTpl) j['tplDue'] = defaultDueTpl;
    if (strv('tplDue', '') == _oldDueTpl) j['tplDue'] = defaultDueTpl;
    tplDue = strv('tplDue', tplDue);
    tplAccount = strv('tplAccount', tplAccount);
    pin = strv('pin', pin);
    currency = strv('currency', currency);
    setupShown = boolv('setupShown', setupShown);
    loginSkipped = boolv('loginSkipped', loginSkipped);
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
