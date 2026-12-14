import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

final money = NumberFormat('#,##0.##', 'en_US');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDb.instance.database;
  runApp(const FamilyExpenseApp());
}

class FamilyExpenseApp extends StatelessWidget {
  const FamilyExpenseApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'مدیریت دخل و مصارف',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF167D55)),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF7F8F7),
    ),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child!,
    ),
    home: const PinGate(),
  );
}

class LocalDb {
  LocalDb._();
  static final instance = LocalDb._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final base = await getDatabasesPath();
    _db = await openDatabase(
      p.join(base, 'family_expenses.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE persons (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL UNIQUE,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            receipt_no TEXT NOT NULL UNIQUE,
            kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
            amount REAL NOT NULL,
            person_id INTEGER NOT NULL,
            note TEXT,
            created_at TEXT NOT NULL,
            FOREIGN KEY(person_id) REFERENCES persons(id)
          )
        ''');
        final now = DateTime.now().toIso8601String();
        for (final name in ['خودم', 'مادر', 'پدر', 'برادر', 'خواهر', 'همسر', 'سایر']) {
          await db.insert('persons', {'name': name, 'created_at': now});
        }
      },
    );
    return _db!;
  }

  Future<List<Map<String, Object?>>> persons() async =>
      (await database).query('persons', orderBy: 'id ASC');

  Future<List<Map<String, Object?>>> transactions() async =>
      (await database).rawQuery('''
        SELECT t.*, p.name AS person_name
        FROM transactions t JOIN persons p ON p.id=t.person_id
        ORDER BY t.id DESC
      ''');

  Future<void> addPerson(String name) async {
    await (await database).insert('persons', {
      'name': name.trim(),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> addTransaction({
    required String kind,
    required double amount,
    required int personId,
    required String note,
  }) async {
    final db = await database;
    final id = DateTime.now().microsecondsSinceEpoch;
    final receipt = 'FAM-${id.toString()}';
    await db.insert('transactions', {
      'receipt_no': receipt,
      'kind': kind,
      'amount': amount,
      'person_id': personId,
      'note': note.trim(),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> deleteTransaction(int id) async =>
      (await database).delete('transactions', where: 'id=?', whereArgs: [id]);
}

class PinGate extends StatefulWidget {
  const PinGate({super.key});
  @override
  State<PinGate> createState() => _PinGateState();
}

class _PinGateState extends State<PinGate> {
  final pin = TextEditingController();
  final confirm = TextEditingController();
  bool setup = false;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() { setup = prefs.getString('app_pin') == null; loading = false; });
  }

  Future<void> _submit() async {
    final prefs = await SharedPreferences.getInstance();
    if (pin.text.length < 4) {
      setState(() => error = 'رمز باید حداقل ۴ رقم باشد.');
      return;
    }
    if (setup) {
      if (pin.text != confirm.text) {
        setState(() => error = 'رمزها یکسان نیستند.');
        return;
      }
      await prefs.setString('app_pin', pin.text);
    } else if (prefs.getString('app_pin') != pin.text) {
      setState(() => error = 'رمز ورود نادرست است.');
      return;
    }
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomePage()));
  }

  @override
  void dispose() { pin.dispose(); confirm.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.account_balance_wallet, size: 72, color: Color(0xFF167D55)),
                const SizedBox(height: 18),
                const Text('مدیریت دخل و مصارف خانواده',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Text(setup ? 'برای محافظت از اطلاعات، رمز بسازید.' : 'رمز ورود را وارد کنید.',
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 24),
                TextField(controller: pin, obscureText: true, keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'رمز ورود', border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock))),
                if (setup) ...[
                  const SizedBox(height: 12),
                  TextField(controller: confirm, obscureText: true, keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'تکرار رمز', border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock_outline))),
                ],
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
                  child: Text(error!, style: const TextStyle(color: Colors.red))),
                const SizedBox(height: 18),
                FilledButton(onPressed: _submit, child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(setup ? 'ساخت رمز و ورود' : 'ورود'),
                )),
                const SizedBox(height: 14),
                const Text('این برنامه کاملاً آفلاین است؛ اطلاعات فقط در همین گوشی ذخیره می‌شود.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  bool loading = true;
  List<Map<String, Object?>> people = [];
  List<Map<String, Object?>> entries = [];

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    setState(() => loading = true);
    people = await LocalDb.instance.persons();
    entries = await LocalDb.instance.transactions();
    if (mounted) setState(() => loading = false);
  }

  double sum(String kind) => entries.where((e) => e['kind'] == kind)
      .fold<double>(0, (s, e) => s + (e['amount'] as num).toDouble());

  Future<void> addEntry() async {
    final result = await showDialog<bool>(context: context,
      builder: (_) => EntryDialog(people: people));
    if (result == true) refresh();
  }

  Future<void> addPerson() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('افزودن شخص'),
      content: TextField(controller: controller, autofocus: true,
        decoration: const InputDecoration(labelText: 'نام شخص')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لغو')),
        FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim().isNotEmpty),
          child: const Text('ذخیره')),
      ],
    ));
    if (ok == true) {
      try {
        await LocalDb.instance.addPerson(controller.text);
        await refresh();
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('این نام قبلاً ثبت شده است.')));
      }
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _dashboard(),
      _history(),
      _people(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('مدیریت دخل و مصارف'),
        actions: [
          IconButton(onPressed: refresh, icon: const Icon(Icons.refresh), tooltip: 'تازه‌سازی'),
          IconButton(onPressed: () async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove('app_pin');
            if (!mounted) return;
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PinGate()));
          }, icon: const Icon(Icons.lock_reset), tooltip: 'تغییر رمز'),
        ],
      ),
      floatingActionButton: tab == 2 ? FloatingActionButton.extended(
        onPressed: addPerson, icon: const Icon(Icons.person_add), label: const Text('افزودن شخص')) :
        FloatingActionButton.extended(onPressed: addEntry,
          icon: const Icon(Icons.add), label: const Text('ثبت دخل / مصرف')),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        RefreshIndicator(onRefresh: refresh, child: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'خانه'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'رسیدها'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'اشخاص'),
        ],
      ),
    );
  }

  Widget _dashboard() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('خلاصه حساب', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _summary('مجموع دخل', sum('income'), Colors.green)),
        const SizedBox(width: 10),
        Expanded(child: _summary('مجموع مصرف', sum('expense'), Colors.red)),
      ]),
      const SizedBox(height: 10),
      _summary('موجودی باقی‌مانده', sum('income') - sum('expense'), Colors.blue),
      const SizedBox(height: 22),
      const Text('مصرف هر شخص', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      ...people.map((person) {
        final id = person['id'];
        final spent = entries.where((e) => e['person_id'] == id && e['kind'] == 'expense')
          .fold<double>(0, (s, e) => s + (e['amount'] as num).toDouble());
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(person['name'].toString()),
          trailing: Text('${money.format(spent)} AFN', style: const TextStyle(fontWeight: FontWeight.bold)),
        ));
      }),
      const SizedBox(height: 80),
    ],
  );

  Widget _summary(String title, double amount, Color color) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 8),
        FittedBox(child: Text('${money.format(amount)} AFN',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: color))),
      ],
    )),
  );

  Widget _history() => entries.isEmpty
    ? const ListView(children: [SizedBox(height: 150), Center(child: Text('هنوز رسیدی ثبت نشده است.'))])
    : ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        final income = e['kind'] == 'income';
        final date = DateTime.parse(e['created_at'].toString()).toLocal();
        return Card(child: ListTile(
          leading: CircleAvatar(
            backgroundColor: income ? Colors.green.shade50 : Colors.red.shade50,
            child: Icon(income ? Icons.south_west : Icons.north_east,
              color: income ? Colors.green : Colors.red)),
          title: Text('${income ? 'دخل' : 'مصرف'}: ${e['person_name']}'),
          subtitle: Text('${e['note'] ?? 'بدون توضیحات'}\nرسید: ${e['receipt_no']}\n${DateFormat('yyyy/MM/dd  HH:mm').format(date)}'),
          isThreeLine: true,
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${income ? '+' : '-'}${money.format(e['amount'])}',
              style: TextStyle(fontWeight: FontWeight.bold, color: income ? Colors.green : Colors.red)),
            const Text('AFN', style: TextStyle(fontSize: 11)),
          ]),
          onLongPress: () async {
            final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
              title: const Text('حذف رسید'),
              content: const Text('این تراکنش حذف شود؟'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لغو')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
              ],
            ));
            if (yes == true) {
              await LocalDb.instance.deleteTransaction(e['id'] as int);
              refresh();
            }
          },
        ));
      },
    );

  Widget _people() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      const Padding(padding: EdgeInsets.all(8), child: Text('اشخاص حساب',
        style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
      ...people.map((person) {
        final id = person['id'];
        final spent = entries.where((e) => e['person_id'] == id && e['kind'] == 'expense')
          .fold<double>(0, (s, e) => s + (e['amount'] as num).toDouble());
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(person['name'].toString()),
          subtitle: Text('مجموع مصرف: ${money.format(spent)} AFN'),
        ));
      }),
      const SizedBox(height: 80),
    ],
  );
}

class EntryDialog extends StatefulWidget {
  final List<Map<String, Object?>> people;
  const EntryDialog({super.key, required this.people});
  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  final amount = TextEditingController();
  final note = TextEditingController();
  String kind = 'expense';
  int? personId;
  String? error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.people.isNotEmpty) personId = widget.people.first['id'] as int;
  }

  Future<void> save() async {
    final value = double.tryParse(amount.text.replaceAll(',', '').trim());
    if (value == null || value <= 0 || personId == null) {
      setState(() => error = 'مبلغ و شخص را درست انتخاب کنید.');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      await LocalDb.instance.addTransaction(
        kind: kind, amount: value, personId: personId!, note: note.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => error = 'ثبت انجام نشد: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() { amount.dispose(); note.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ثبت تراکنش و رسید'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(
        value: kind,
        decoration: const InputDecoration(labelText: 'نوع تراکنش'),
        items: const [
          DropdownMenuItem(value: 'income', child: Text('دخل / پول دریافت کردم')),
          DropdownMenuItem(value: 'expense', child: Text('مصرف / پول پرداخت کردم')),
        ],
        onChanged: (v) => setState(() => kind = v!),
      ),
      DropdownButtonFormField<int>(
        value: personId,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'به حساب چه کسی ثبت شود؟'),
        items: widget.people.map((person) => DropdownMenuItem<int>(
          value: person['id'] as int, child: Text(person['name'].toString()))).toList(),
        onChanged: (v) => setState(() => personId = v),
      ),
      TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'مبلغ (افغانی)')),
      TextField(controller: note, decoration: const InputDecoration(labelText: 'دلیل / توضیحات')),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text(error!, style: const TextStyle(color: Colors.red))),
    ])),
    actions: [
      TextButton(onPressed: saving ? null : () => Navigator.pop(context, false), child: const Text('لغو')),
      FilledButton(onPressed: saving ? null : save, child: Text(saving ? 'در حال ثبت...' : 'ثبت و ساخت رسید')),
    ],
  );
}
