import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'cloud.dart';
import 'notify.dart';
import 'utils.dart';

/// Screens listen to this and reload when data changes.
final ValueNotifier<int> dataVersion = ValueNotifier<int>(0);
Timer? _rescheduleTimer;

/// Call after every change: refreshes screens and re-plans notifications.
void dataChanged() {
  dataVersion.value++;
  _rescheduleTimer?.cancel();
  _rescheduleTimer = Timer(const Duration(seconds: 2), () {
    Notifier.rescheduleAll();
  });
  Cloud.scheduleBackup();
}

double _d(Object? v) => v is num ? v.toDouble() : 0;
int _i(Object? v) => v is num ? v.toInt() : 0;
int? _ni(Object? v) => v is num ? v.toInt() : null;
String _s(Object? v) => v == null ? '' : v.toString();

class Customer {
  Customer({
    this.id,
    required this.name,
    this.phone = '',
    this.tag = '',
    this.note = '',
    this.activeSubs = 0,
    this.nextExpiry,
    this.due = 0,
  });

  int? id;
  String name;
  String phone;
  String tag;
  String note;
  int activeSubs;
  DateTime? nextExpiry;
  double due;

  factory Customer.fromMap(Map<String, Object?> m) => Customer(
        id: _ni(m['id']),
        name: _s(m['name']),
        phone: _s(m['phone']),
        tag: _s(m['tag']),
        note: _s(m['note']),
        activeSubs: _i(m['active_subs']),
        nextExpiry: parseIso(m['next_expiry']),
        due: _d(m['due']),
      );

  Map<String, Object?> toMap() => {'name': name, 'phone': phone, 'tag': tag, 'note': note};
}

class Account {
  Account({
    this.id,
    required this.service,
    this.login = '',
    this.password = '',
    this.supplier = '',
    this.cost = 0,
    this.expiry,
    this.slotsPerProfile = 2,
    this.note = '',
    this.mailPassword = '',
    this.plan = '',
    this.status = 'active',
    this.style = 'profiles',
    this.users = 0,
    this.profileCount = 0,
  });

  int? id;
  String service;
  String login;
  String password;
  String supplier;
  double cost;
  DateTime? expiry;
  int slotsPerProfile;
  String note;
  int users;
  int profileCount;
  String mailPassword;
  String plan; // e.g. "5 TB · 18 months"
  String status; // active | dead
  String style; // profiles | family | login

  bool get isDead => status == 'dead';
  bool get usesProfiles => style == 'profiles';
  String get title => login.isEmpty ? service : '$service · $login';
  /// Total spots: profiles × people per profile, or just the spots for family/login accounts.
  int get capacity => usesProfiles ? profileCount * slotsPerProfile : slotsPerProfile;

  factory Account.fromMap(Map<String, Object?> m) => Account(
        id: _ni(m['id']),
        service: _s(m['service']),
        login: _s(m['login']),
        password: _s(m['password']),
        supplier: _s(m['supplier']),
        cost: _d(m['cost']),
        expiry: parseIso(m['expiry']),
        slotsPerProfile: _i(m['slots_per_profile']) == 0 ? 1 : _i(m['slots_per_profile']),
        note: _s(m['note']),
        mailPassword: _s(m['mail_password']),
        plan: _s(m['plan']),
        status: _s(m['status']).isEmpty ? 'active' : _s(m['status']),
        style: _s(m['style']).isEmpty ? 'profiles' : _s(m['style']),
        users: _i(m['users']),
        profileCount: _i(m['profile_count']),
      );

  Map<String, Object?> toMap() => {
        'service': service,
        'login': login,
        'password': password,
        'supplier': supplier,
        'cost': cost,
        'expiry': expiry == null ? null : toIso(expiry!),
        'slots_per_profile': slotsPerProfile,
        'note': note,
        'mail_password': mailPassword,
        'plan': plan,
        'status': status,
        'style': style,
      };
}

class Profile {
  Profile({this.id, required this.accountId, required this.name, this.pin = ''});

  int? id;
  int accountId;
  String name;
  String pin;

  factory Profile.fromMap(Map<String, Object?> m) => Profile(
        id: _ni(m['id']),
        accountId: _i(m['account_id']),
        name: _s(m['name']),
        pin: _s(m['pin']),
      );

  Map<String, Object?> toMap() => {'account_id': accountId, 'name': name, 'pin': pin};
}

class Sub {
  Sub({
    this.id,
    required this.customerId,
    required this.product,
    this.accountId,
    this.profileId,
    required this.start,
    required this.expiry,
    this.price = 0,
    this.cost = 0,
    this.active = true,
    this.note = '',
    this.type = 'shared',
    this.login = '',
    this.customerName = '',
    this.phone = '',
    this.accountService = '',
    this.accountLogin = '',
    this.accountPassword = '',
    this.profileName = '',
    this.profilePin = '',
    this.accountStyle = '',
    this.quota = '',
  });

  int? id;
  int customerId;
  String product;
  int? accountId;
  int? profileId;
  DateTime start;
  DateTime expiry;
  double price;
  double cost;
  bool active;
  String note;
  String type; // 'shared' or 'personal'
  String login; // customer's own email for personal accounts

  bool get isPersonal => type == 'personal';

  // Joined (read-only) values.
  String customerName;
  String phone;
  String accountService;
  String accountLogin;
  String accountPassword;
  String profileName;
  String profilePin;
  String accountStyle;

  /// Personal and family subscriptions get the detailed renewal message.
  bool get detailedMessage => isPersonal || accountStyle == 'family';
  String quota; // e.g. "100 GB" for family storage

  /// Saved without an end date (e.g. imported from Keep).
  bool get noEnd => expiry.year >= 9999;

  /// Customer's own mails, stored one per line as "email|quota".
  List<({String email, String quota})> get mails {
    final out = <({String email, String quota})>[];
    for (final line in login.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      final i = t.indexOf('|');
      out.add(i < 0 ? (email: t, quota: '') : (email: t.substring(0, i).trim(), quota: t.substring(i + 1).trim()));
    }
    if (out.length == 1 && out[0].quota.isEmpty && quota.isNotEmpty) {
      out[0] = (email: out[0].email, quota: quota);
    }
    return out;
  }

  String get mailText => mails.map((m) => m.email).join(', ');

  /// Customer label: name, or email when there is no name.
  String get who => customerName.isNotEmpty ? customerName : mailText;

  String get place {
    final parts = <String>[];
    if (isPersonal) {
      parts.add('Personal');
      if (login.isNotEmpty) parts.add(mailText);
      return parts.join(' · ');
    }
    if (accountLogin.isNotEmpty) {
      parts.add(accountLogin);
    } else if (accountId != null && accountService.isNotEmpty) {
      parts.add(accountService);
    }
    if (profileName.isNotEmpty) parts.add(profileName);
    return parts.join(' · ');
  }

  factory Sub.fromMap(Map<String, Object?> m) => Sub(
        id: _ni(m['id']),
        customerId: _i(m['customer_id']),
        product: _s(m['product']),
        accountId: _ni(m['account_id']),
        profileId: _ni(m['profile_id']),
        start: parseIso(m['start']) ?? today(),
        expiry: parseIso(m['expiry']) ?? today(),
        price: _d(m['price']),
        cost: _d(m['cost']),
        active: _i(m['active']) == 1,
        note: _s(m['note']),
        type: _s(m['type']).isEmpty ? 'shared' : _s(m['type']),
        login: _s(m['login']),
        customerName: _s(m['c_name']),
        phone: _s(m['c_phone']),
        accountService: _s(m['a_service']),
        accountLogin: _s(m['a_login']),
        accountPassword: _s(m['a_password']),
        profileName: _s(m['p_name']),
        profilePin: _s(m['p_pin']),
        accountStyle: _s(m['a_style']),
        quota: _s(m['quota']),
      );

  Map<String, Object?> toMap() => {
        'customer_id': customerId,
        'product': product,
        'account_id': accountId,
        'profile_id': profileId,
        'start': toIso(start),
        'expiry': toIso(expiry),
        'price': price,
        'cost': cost,
        'active': active ? 1 : 0,
        'note': note,
        'type': type,
        'login': login,
        'quota': quota,
      };
}

class Due {
  Due({
    this.id,
    required this.customerId,
    this.title = '',
    this.total = 0,
    this.promised,
    required this.created,
    this.note = '',
    this.paid = 0,
    this.customerName = '',
    this.phone = '',
  });

  int? id;
  int customerId;
  String title;
  double total;
  DateTime? promised;
  DateTime created;
  String note;
  double paid;
  String customerName;
  String phone;

  double get remaining => total - paid;
  bool get isOpen => remaining > 0.009;

  factory Due.fromMap(Map<String, Object?> m) => Due(
        id: _ni(m['id']),
        customerId: _i(m['customer_id']),
        title: _s(m['title']),
        total: _d(m['total']),
        promised: parseIso(m['promised']),
        created: parseIso(m['created']) ?? today(),
        note: _s(m['note']),
        paid: _d(m['paid']),
        customerName: _s(m['c_name']),
        phone: _s(m['c_phone']),
      );

  Map<String, Object?> toMap() => {
        'customer_id': customerId,
        'title': title,
        'total': total,
        'promised': promised == null ? null : toIso(promised!),
        'created': toIso(created),
        'note': note,
      };
}

class Payment {
  Payment({this.id, required this.dueId, required this.amount, this.method = '', required this.date});

  int? id;
  int dueId;
  double amount;
  String method;
  DateTime date;

  factory Payment.fromMap(Map<String, Object?> m) => Payment(
        id: _ni(m['id']),
        dueId: _i(m['due_id']),
        amount: _d(m['amount']),
        method: _s(m['method']),
        date: parseIso(m['date']) ?? today(),
      );

  Map<String, Object?> toMap() =>
      {'due_id': dueId, 'amount': amount, 'method': method, 'date': toIso(date)};
}

class DB {
  static Database? _db;

  static Future<Database> get db async => _db ??= await _open();

  static const List<String> tables = [
    'settings',
    'customers',
    'accounts',
    'profiles',
    'subs',
    'dues',
    'payments',
    'sales',
  ];

  static const List<String> _schema = [
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT)',
    "CREATE TABLE customers (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT DEFAULT '', tag TEXT DEFAULT '', note TEXT DEFAULT '', created TEXT)",
    "CREATE TABLE accounts (id INTEGER PRIMARY KEY AUTOINCREMENT, service TEXT NOT NULL, login TEXT DEFAULT '', password TEXT DEFAULT '', supplier TEXT DEFAULT '', cost REAL DEFAULT 0, expiry TEXT, slots_per_profile INTEGER DEFAULT 2, note TEXT DEFAULT '', mail_password TEXT DEFAULT '', plan TEXT DEFAULT '', status TEXT DEFAULT 'active', style TEXT DEFAULT 'profiles')",
    "CREATE TABLE profiles (id INTEGER PRIMARY KEY AUTOINCREMENT, account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE CASCADE, name TEXT NOT NULL, pin TEXT DEFAULT '')",
    "CREATE TABLE subs (id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id) ON DELETE CASCADE, product TEXT NOT NULL, account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL, profile_id INTEGER REFERENCES profiles(id) ON DELETE SET NULL, start TEXT, expiry TEXT NOT NULL, price REAL DEFAULT 0, cost REAL DEFAULT 0, active INTEGER DEFAULT 1, note TEXT DEFAULT '', type TEXT DEFAULT 'shared', login TEXT DEFAULT '', quota TEXT DEFAULT '')",
    "CREATE TABLE dues (id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id) ON DELETE CASCADE, title TEXT DEFAULT '', total REAL DEFAULT 0, promised TEXT, created TEXT, note TEXT DEFAULT '')",
    "CREATE TABLE payments (id INTEGER PRIMARY KEY AUTOINCREMENT, due_id INTEGER NOT NULL REFERENCES dues(id) ON DELETE CASCADE, amount REAL DEFAULT 0, method TEXT DEFAULT '', date TEXT)",
    "CREATE TABLE sales (id INTEGER PRIMARY KEY AUTOINCREMENT, sub_id INTEGER REFERENCES subs(id) ON DELETE SET NULL, customer_id INTEGER REFERENCES customers(id) ON DELETE SET NULL, product TEXT, date TEXT, price REAL DEFAULT 0, cost REAL DEFAULT 0, kind TEXT DEFAULT 'new')",
    'CREATE INDEX idx_subs_customer ON subs(customer_id)',
    'CREATE INDEX idx_subs_account ON subs(account_id)',
    'CREATE INDEX idx_dues_customer ON dues(customer_id)',
    'CREATE INDEX idx_payments_due ON payments(due_id)',
  ];

  static Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'renewal_manager.db');
    return openDatabase(
      path,
      version: 3,
      onUpgrade: (db, oldV, newV) async {
        if (oldV < 2) {
          await db.execute("ALTER TABLE subs ADD COLUMN type TEXT DEFAULT 'shared'");
          await db.execute("ALTER TABLE subs ADD COLUMN login TEXT DEFAULT ''");
          await db.execute("UPDATE subs SET type = 'personal' WHERE account_id IS NULL");
        }
        if (oldV < 3) {
          await db.execute("ALTER TABLE accounts ADD COLUMN mail_password TEXT DEFAULT ''");
          await db.execute("ALTER TABLE accounts ADD COLUMN plan TEXT DEFAULT ''");
          await db.execute("ALTER TABLE accounts ADD COLUMN status TEXT DEFAULT 'active'");
          await db.execute("ALTER TABLE accounts ADD COLUMN style TEXT DEFAULT 'profiles'");
          await db.execute("ALTER TABLE subs ADD COLUMN quota TEXT DEFAULT ''");
          await db.execute(
              "UPDATE accounts SET style = 'login' WHERE id NOT IN (SELECT DISTINCT account_id FROM profiles)");
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        for (final sql in _schema) {
          await db.execute(sql);
        }
      },
    );
  }

  // ---------- Settings ----------
  static Future<String?> getSetting(String key) async {
    final r = await (await db).query('settings', where: 'key = ?', whereArgs: [key]);
    if (r.isEmpty) return null;
    return r.first['value'] as String?;
  }

  static Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- Customers ----------
  static const String _customerSql = '''
SELECT c.*,
  (SELECT COUNT(*) FROM subs s WHERE s.customer_id = c.id AND s.active = 1) AS active_subs,
  (SELECT MIN(s.expiry) FROM subs s WHERE s.customer_id = c.id AND s.active = 1) AS next_expiry,
  COALESCE((SELECT SUM(d.total) FROM dues d WHERE d.customer_id = c.id), 0)
   - COALESCE((SELECT SUM(x.amount) FROM payments x JOIN dues d ON d.id = x.due_id WHERE d.customer_id = c.id), 0) AS due
FROM customers c''';

  static Future<List<Customer>> customers() async {
    final r = await (await db).rawQuery('$_customerSql ORDER BY c.name COLLATE NOCASE');
    return r.map(Customer.fromMap).toList();
  }

  static Future<Customer?> customer(int id) async {
    final r = await (await db).rawQuery('$_customerSql WHERE c.id = ?', [id]);
    return r.isEmpty ? null : Customer.fromMap(r.first);
  }

  static Future<int> saveCustomer(Customer c) async {
    final d = await db;
    if (c.id == null) {
      return d.insert('customers', {...c.toMap(), 'created': toIso(today())});
    }
    await d.update('customers', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  static Future<void> deleteCustomer(int id) async {
    await (await db).delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Subscriptions ----------
  static const String _subSql = '''
SELECT s.*, c.name AS c_name, c.phone AS c_phone,
  a.service AS a_service, a.login AS a_login, a.password AS a_password, p.name AS p_name, p.pin AS p_pin, a.style AS a_style
FROM subs s
JOIN customers c ON c.id = s.customer_id
LEFT JOIN accounts a ON a.id = s.account_id
LEFT JOIN profiles p ON p.id = s.profile_id''';

  static Future<List<Sub>> subs({int? customerId, int? accountId, bool? active}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (customerId != null) {
      where.add('s.customer_id = ?');
      args.add(customerId);
    }
    if (accountId != null) {
      where.add('s.account_id = ?');
      args.add(accountId);
    }
    if (active != null) {
      where.add('s.active = ?');
      args.add(active ? 1 : 0);
    }
    final whereSql = where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}';
    final r = await (await db).rawQuery('$_subSql$whereSql ORDER BY s.expiry', args);
    return r.map(Sub.fromMap).toList();
  }

  static Future<int> saveSub(Sub s) async {
    final d = await db;
    if (s.id == null) {
      final id = await d.insert('subs', s.toMap());
      await d.insert('sales', {
        'sub_id': id,
        'customer_id': s.customerId,
        'product': s.product,
        'date': toIso(today()),
        'price': s.price,
        'cost': s.cost,
        'kind': 'new',
      });
      return id;
    }
    await d.update('subs', s.toMap(), where: 'id = ?', whereArgs: [s.id]);
    return s.id!;
  }

  static Future<void> renewSub(Sub s, DateTime newExpiry, double price) async {
    final d = await db;
    await d.update('subs', {'expiry': toIso(newExpiry), 'price': price, 'active': 1},
        where: 'id = ?', whereArgs: [s.id]);
    await d.insert('sales', {
      'sub_id': s.id,
      'customer_id': s.customerId,
      'product': s.product,
      'date': toIso(today()),
      'price': price,
      'cost': s.cost,
      'kind': 'renew',
    });
  }

  static Future<void> setSubActive(int id, bool active) async {
    await (await db).update('subs', {'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteSub(int id) async {
    await (await db).delete('subs', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Accounts & profiles ----------
  static const String _accountSql = '''
SELECT a.*,
  (SELECT COUNT(*) FROM subs s WHERE s.account_id = a.id AND s.active = 1) AS users,
  (SELECT COUNT(*) FROM profiles p WHERE p.account_id = a.id) AS profile_count
FROM accounts a''';

  static Future<List<Account>> accounts() async {
    final r =
        await (await db).rawQuery('$_accountSql ORDER BY a.service COLLATE NOCASE, a.login');
    return r.map(Account.fromMap).toList();
  }

  static Future<Account?> account(int id) async {
    final r = await (await db).rawQuery('$_accountSql WHERE a.id = ?', [id]);
    return r.isEmpty ? null : Account.fromMap(r.first);
  }

  static Future<int> saveAccount(Account a, {int newProfiles = 0}) async {
    final d = await db;
    if (a.id == null) {
      final id = await d.insert('accounts', a.toMap());
      for (var i = 1; i <= newProfiles; i++) {
        await d.insert('profiles', {'account_id': id, 'name': 'Profile $i', 'pin': ''});
      }
      return id;
    }
    await d.update('accounts', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
    return a.id!;
  }

  /// Moves every active member to another account. Profile N goes to profile N.
  static Future<int> moveMembers(int fromId, int toId) async {
    final d = await db;
    final fromP = await profiles(fromId);
    final toP = await profiles(toId);
    final users = await subs(accountId: fromId, active: true);
    for (final u in users) {
      int? newProfile;
      final i = fromP.indexWhere((p) => p.id == u.profileId);
      if (i >= 0 && i < toP.length) newProfile = toP[i].id;
      await d.update('subs', {'account_id': toId, 'profile_id': newProfile}, where: 'id = ?', whereArgs: [u.id]);
    }
    return users.length;
  }

  static Future<void> deleteAccount(int id) async {
    await (await db).delete('accounts', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Profile>> profiles(int accountId) async {
    final r = await (await db)
        .query('profiles', where: 'account_id = ?', whereArgs: [accountId], orderBy: 'id');
    return r.map(Profile.fromMap).toList();
  }

  static Future<int> saveProfile(Profile pr) async {
    final d = await db;
    if (pr.id == null) return d.insert('profiles', pr.toMap());
    await d.update('profiles', pr.toMap(), where: 'id = ?', whereArgs: [pr.id]);
    return pr.id!;
  }

  static Future<void> deleteProfile(int id) async {
    await (await db).delete('profiles', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Dues & payments ----------
  static const String _dueSql = '''
SELECT d.*, c.name AS c_name, c.phone AS c_phone,
  COALESCE((SELECT SUM(x.amount) FROM payments x WHERE x.due_id = d.id), 0) AS paid
FROM dues d
JOIN customers c ON c.id = d.customer_id''';

  static Future<List<Due>> dues({int? customerId}) async {
    final where = customerId == null ? '' : ' WHERE d.customer_id = ?';
    final r = await (await db).rawQuery(
      '$_dueSql$where ORDER BY (d.promised IS NULL), d.promised, d.id',
      customerId == null ? <Object?>[] : <Object?>[customerId],
    );
    return r.map(Due.fromMap).toList();
  }

  static Future<Due?> due(int id) async {
    final r = await (await db).rawQuery('$_dueSql WHERE d.id = ?', [id]);
    return r.isEmpty ? null : Due.fromMap(r.first);
  }

  static Future<int> saveDue(Due du) async {
    final d = await db;
    if (du.id == null) return d.insert('dues', du.toMap());
    await d.update('dues', du.toMap(), where: 'id = ?', whereArgs: [du.id]);
    return du.id!;
  }

  static Future<void> deleteDue(int id) async {
    await (await db).delete('dues', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Payment>> payments(int dueId) async {
    final r = await (await db)
        .query('payments', where: 'due_id = ?', whereArgs: [dueId], orderBy: 'date, id');
    return r.map(Payment.fromMap).toList();
  }

  static Future<void> addPayment(Payment pay) async {
    await (await db).insert('payments', pay.toMap());
  }

  static Future<void> deletePayment(int id) async {
    await (await db).delete('payments', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Backup ----------
  static Future<String> exportJson() async {
    final d = await db;
    final out = <String, Object?>{
      'app': 'renewal_manager',
      'version': 1,
      'exported': DateTime.now().toIso8601String(),
    };
    for (final t in tables) {
      out[t] = await d.query(t);
    }
    return jsonEncode(out);
  }

  static Future<void> importJson(String text) async {
    final j = jsonDecode(text.trim());
    if (j is! Map || j['app'] != 'renewal_manager') {
      throw const FormatException('This is not a Renewal Manager backup.');
    }
    final d = await db;
    await d.transaction((txn) async {
      for (final t in tables.reversed) {
        await txn.delete(t);
      }
      for (final t in tables) {
        final rows = j[t];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is Map) {
            await txn.insert(t, Map<String, Object?>.from(row));
          }
        }
      }
    });
  }
}
