import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(MyFinanceApp(prefs: prefs));
}

final money = NumberFormat.currency(locale: 'en', symbol: '৳', decimalDigits: 0);
final dateFmt = DateFormat('dd MMM yyyy');

class Txn {
  final int? id;
  final String kind, title, category;
  final int amount;
  final DateTime date;
  Txn({this.id, required this.kind, required this.title, required this.category,
    required this.amount, required this.date});
  Map<String, Object?> toMap() => {
    'id': id, 'kind': kind, 'title': title, 'category': category,
    'amount': amount, 'date': date.toIso8601String()
  };
  factory Txn.fromMap(Map<String, Object?> m) => Txn(
    id: m['id'] as int, kind: m['kind'] as String, title: m['title'] as String,
    category: m['category'] as String, amount: m['amount'] as int,
    date: DateTime.parse(m['date'] as String));
}

class FinanceDb {
  static final FinanceDb instance = FinanceDb._();
  FinanceDb._();
  Database? _db;
  Future<Database> get db async {
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'my_finance.db');
    _db = await openDatabase(path, version: 1, onCreate: (d, v) async {
      await d.execute('''CREATE TABLE txns(
        id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL,
        title TEXT NOT NULL, category TEXT NOT NULL, amount INTEGER NOT NULL,
        date TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE budgets(
        category TEXT PRIMARY KEY, amount INTEGER NOT NULL)''');
      final defaults = {
        'Family': 4000, 'Food': 5000, 'University': 2500,
        'Gym': 1000, 'Personal': 2000
      };
      for (final e in defaults.entries) {
        await d.insert('budgets', {'category': e.key, 'amount': e.value});
      }
    });
    return _db!;
  }
  Future<List<Txn>> all() async {
    final rows = await (await db).query('txns', orderBy: 'date DESC');
    return rows.map(Txn.fromMap).toList();
  }
  Future<void> add(Txn t) async => (await db).insert('txns', t.toMap());
  Future<void> delete(int id) async => (await db).delete('txns', where: 'id=?', whereArgs: [id]);
  Future<Map<String,int>> budgets() async {
    final rows = await (await db).query('budgets');
    return {for(final r in rows) r['category'] as String: r['amount'] as int};
  }
  Future<void> setBudget(String category, int amount) async =>
    (await db).insert('budgets', {'category':category,'amount':amount},
      conflictAlgorithm: ConflictAlgorithm.replace);
}

class MyFinanceApp extends StatelessWidget {
  final SharedPreferences prefs;
  const MyFinanceApp({super.key, required this.prefs});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'My Finance',
    theme: ThemeData(
      brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF0B1020),
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF56D6A3), brightness: Brightness.dark),
      cardColor: const Color(0xFF151D31), useMaterial3: true,
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF0B1020), centerTitle: false),
    ),
    home: LockGate(prefs: prefs),
  );
}

class LockGate extends StatefulWidget {
  final SharedPreferences prefs;
  const LockGate({super.key, required this.prefs});
  @override State<LockGate> createState() => _LockGateState();
}
class _LockGateState extends State<LockGate> {
  bool unlocked = false, checking = true;
  final pin = TextEditingController();
  @override void initState() { super.initState(); _check(); }
  Future<void> _check() async {
    final saved = widget.prefs.getString('app_pin');
    if (saved == null) { setState(() { unlocked = true; checking = false; }); return; }
    setState(() => checking = false);
  }
  Future<void> _fingerprint() async {
    try {
      final auth = LocalAuthentication();
      final ok = await auth.authenticate(localizedReason: 'Unlock My Finance',
        options: const AuthenticationOptions(biometricOnly: true));
      if (ok && mounted) setState(() => unlocked = true);
    } catch (_) {}
  }
  @override Widget build(BuildContext context) {
    if (checking) return const Scaffold(body: Center(child:CircularProgressIndicator()));
    if (unlocked) return FinanceHome(prefs: widget.prefs);
    return Scaffold(body: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340), child: Padding(
        padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.account_balance_wallet, size: 54, color: Color(0xFF56D6A3)),
          const SizedBox(height: 16), const Text('My Finance', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          TextField(controller: pin, obscureText: true, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Enter PIN', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          FilledButton(onPressed: () {
            if (pin.text == widget.prefs.getString('app_pin')) setState(() => unlocked = true);
            else ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
          }, child: const Text('Unlock')),
          TextButton.icon(onPressed: _fingerprint, icon: const Icon(Icons.fingerprint), label: const Text('Use fingerprint')),
        ]),
      ),
    )));
  }
}

class FinanceHome extends StatefulWidget {
  final SharedPreferences prefs;
  const FinanceHome({super.key, required this.prefs});
  @override State<FinanceHome> createState() => _FinanceHomeState();
}
class _FinanceHomeState extends State<FinanceHome> {
  int tab = 0;
  List<Txn> txns = [];
  Map<String,int> budgets = {};
  int salary = 16000, partTime = 3000;
  @override void initState() { super.initState(); _load(); salary = widget.prefs.getInt('salary') ?? 16000; partTime = widget.prefs.getInt('part_time') ?? 3000; }
  Future<void> _load() async {
    final t = await FinanceDb.instance.all(); final b = await FinanceDb.instance.budgets();
    if(mounted) setState(() { txns=t; budgets=b; });
  }
  int get income => txns.where((x)=>x.kind=='income').fold(0,(s,x)=>s+x.amount);
  int get expenses => txns.where((x)=>x.kind=='expense').fold(0,(s,x)=>s+x.amount);
  int get savings => txns.where((x)=>x.kind=='saving').fold(0,(s,x)=>s+x.amount);
  int get balance => income-expenses-savings;
  int get plannedBudget => budgets.values.fold(0,(s,x)=>s+x);
  Future<void> _addTxn(String kind) async {
    final title = TextEditingController();
    final amount = TextEditingController();
    String category = kind=='income' ? 'Salary' : kind=='saving' ? 'Part-time Savings' : (budgets.keys.isNotEmpty ? budgets.keys.first : 'Other');
    final categories = kind=='income' ? ['Salary','Part-time','Other Income'] :
      kind=='saving' ? ['Part-time Savings','Regular Savings','Emergency Fund','Laptop Fund'] :
      [...budgets.keys, 'Transport','Medical','Shopping','Other'];
    final ok = await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(
      title: Text(kind=='income'?'Add Income':kind=='saving'?'Add Savings':'Add Expense'),
      content: SingleChildScrollView(child: Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title, decoration:const InputDecoration(labelText:'Description')),
        TextField(controller:amount, keyboardType:TextInputType.number, decoration:const InputDecoration(labelText:'Amount (৳)')),
        const SizedBox(height:8),
        DropdownButtonFormField<String>(value:category, items:categories.map((c)=>DropdownMenuItem(value:c,child:Text(c))).toList(),
          onChanged:(v)=>setD(()=>category=v??category), decoration:const InputDecoration(labelText:'Category')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))],
    )));
    final n=int.tryParse(amount.text.trim());
    if(ok==true && n!=null && n>0) {
      await FinanceDb.instance.add(Txn(kind:kind,title:title.text.trim().isEmpty?category:title.text.trim(),
        category:category,amount:n,date:DateTime.now()));
      await _load();
    }
  }
  Future<void> _settings() async {
    final s=TextEditingController(text:salary.toString());
    final pt=TextEditingController(text:partTime.toString());
    final pin=TextEditingController(text:widget.prefs.getString('app_pin')??'');
    await showDialog(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Settings'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:s,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Main monthly salary (৳)')),
        TextField(controller:pt,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Part-time monthly income (৳)')),
        TextField(controller:pin,keyboardType:TextInputType.number,obscureText:true,maxLength:6,decoration:const InputDecoration(labelText:'App PIN (4–6 digits; blank disables PIN)')),
        const SizedBox(height:8),
        const Text('Part-time income is planned for savings. Add the received amount under Add Savings when you receive it.',style:TextStyle(fontSize:12)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:() async {
          final sv=int.tryParse(s.text)??16000, pv=int.tryParse(pt.text)??3000;
          await widget.prefs.setInt('salary',sv); await widget.prefs.setInt('part_time',pv);
          if(pin.text.trim().isEmpty) await widget.prefs.remove('app_pin');
          else if(pin.text.trim().length>=4) await widget.prefs.setString('app_pin',pin.text.trim());
          if(mounted) setState(() { salary=sv; partTime=pv; });
          if(ctx.mounted) Navigator.pop(ctx);
        },child:const Text('Save'))],
    ));
  }
  @override Widget build(BuildContext context) {
    final pages=[_dashboard(),_transactions(),_budgets()];
    return Scaffold(
      appBar:AppBar(title:const Text('My Finance',style:TextStyle(fontWeight:FontWeight.bold)),
        actions:[IconButton(onPressed:_settings,icon:const Icon(Icons.settings_outlined))]),
      body:pages[tab],
      floatingActionButton: tab==1 ? FloatingActionButton(onPressed:()=>_addTxn('expense'),child:const Icon(Icons.add)) : null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),
        destinations:const [
          NavigationDestination(icon:Icon(Icons.dashboard_outlined),selectedIcon:Icon(Icons.dashboard),label:'Overview'),
          NavigationDestination(icon:Icon(Icons.receipt_long_outlined),selectedIcon:Icon(Icons.receipt_long),label:'Activity'),
          NavigationDestination(icon:Icon(Icons.pie_chart_outline),selectedIcon:Icon(Icons.pie_chart),label:'Budget'),
        ]),
    );
  }
  Widget _dashboard()=>RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[
    _balanceCard(),
    const SizedBox(height:14),
    Row(children:[
      Expanded(child:_stat('Income',income,Icons.south_west,Colors.green)),
      const SizedBox(width:10),Expanded(child:_stat('Expenses',expenses,Icons.north_east,Colors.orange)),
    ]),
    const SizedBox(height:10),
    Row(children:[
      Expanded(child:_stat('Savings',savings,Icons.savings_outlined,Colors.teal)),
      const SizedBox(width:10),Expanded(child:_stat('Balance',balance,Icons.account_balance_wallet_outlined,Colors.blue)),
    ]),
    const SizedBox(height:20),
    const Text('Monthly plan',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    _planRow('Main salary',salary),
    _planRow('Part-time → savings',partTime),
    _planRow('Planned expenses',plannedBudget),
    _planRow('Planned regular savings',1500),
    const SizedBox(height:16),
    const Text('Quick actions',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    Wrap(spacing:8,runSpacing:8,children:[
      ActionChip(avatar:const Icon(Icons.add_card),label:const Text('Income'),onPressed:()=>_addTxn('income')),
      ActionChip(avatar:const Icon(Icons.add),label:const Text('Expense'),onPressed:()=>_addTxn('expense')),
      ActionChip(avatar:const Icon(Icons.savings),label:const Text('Savings'),onPressed:()=>_addTxn('saving')),
    ]),
    const SizedBox(height:16),
    const Text('Recent activity',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...txns.take(5).map(_txnTile),
  ]));
  Widget _balanceCard()=>Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(
    gradient:const LinearGradient(colors:[Color(0xFF173D43),Color(0xFF17243D)]),borderRadius:BorderRadius.circular(20)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('CURRENT BALANCE',style:TextStyle(color:Colors.white70,fontSize:11,letterSpacing:1.2)),
      const SizedBox(height:8),Text(money.format(balance),style:const TextStyle(fontSize:32,fontWeight:FontWeight.bold,color:Colors.white)),
      const SizedBox(height:8),Text('Planned monthly income: ${money.format(salary+partTime)}',style:const TextStyle(color:Colors.white70)),
    ]));
  Widget _stat(String label,int value,IconData icon,Color color)=>Container(padding:const EdgeInsets.all(14),
    decoration:BoxDecoration(color:const Color(0xFF151D31),borderRadius:BorderRadius.circular(16)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Icon(icon,color:color),const SizedBox(height:8),Text(money.format(value),style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
      Text(label,style:const TextStyle(color:Colors.white60,fontSize:12)),
    ]));
  Widget _planRow(String label,int value)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),
    child:Row(children:[Expanded(child:Text(label,style:const TextStyle(color:Colors.white70))),Text(money.format(value),style:const TextStyle(fontWeight:FontWeight.w600))]));
  Widget _transactions()=>ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Activity history',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    if(txns.isEmpty) const Padding(padding:EdgeInsets.all(30),child:Center(child:Text('No transactions yet. Add income, expense or savings.'))),
    ...txns.map(_txnTile),
  ]);
  Widget _txnTile(Txn t)=>Card(color:const Color(0xFF151D31),child:ListTile(
    leading:CircleAvatar(backgroundColor:t.kind=='income'?Colors.green.withOpacity(.15):t.kind=='saving'?Colors.teal.withOpacity(.15):Colors.orange.withOpacity(.15),
      child:Icon(t.kind=='income'?Icons.south_west:t.kind=='saving'?Icons.savings:Icons.north_east,
        color:t.kind=='income'?Colors.green:t.kind=='saving'?Colors.teal:Colors.orange)),
    title:Text(t.title),subtitle:Text('${t.category} • ${dateFmt.format(t.date)}'),
    trailing:Row(mainAxisSize:MainAxisSize.min,children:[
      Text('${t.kind=='expense'?'-': '+'}${money.format(t.amount)}',
        style:TextStyle(fontWeight:FontWeight.bold,color:t.kind=='expense'?Colors.orange:Colors.green)),
      PopupMenuButton<String>(onSelected:(v) async {if(v=='delete'&&t.id!=null){await FinanceDb.instance.delete(t.id!);await _load();}},
        itemBuilder:(_)=>const [PopupMenuItem(value:'delete',child:Text('Delete'))]),
    ]),
  ));
  Widget _budgets()=>ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Monthly fixed budget',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    const SizedBox(height:6),Text('Total planned: ${money.format(plannedBudget)}',style:const TextStyle(color:Colors.white60)),
    const SizedBox(height:12),
    ...budgets.entries.map((e){
      final spent=txns.where((t)=>t.kind=='expense'&&t.category==e.key&&t.date.month==DateTime.now().month&&t.date.year==DateTime.now().year).fold(0,(s,t)=>s+t.amount);
      final ratio=e.value==0?0:(spent/e.value).clamp(0.0,1.0);
      return Card(color:const Color(0xFF151D31),child:ListTile(
        title:Text(e.key),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${money.format(spent)} spent of ${money.format(e.value)}'),
          const SizedBox(height:6),LinearProgressIndicator(value:ratio.toDouble()),
        ]),
        trailing:IconButton(icon:const Icon(Icons.edit_outlined),onPressed:()=>_editBudget(e.key,e.value)),
      ));
    }),
    const SizedBox(height:12),
    OutlinedButton.icon(onPressed:_addBudget,icon:const Icon(Icons.add),label:const Text('Add budget category')),
  ]);
  Future<void> _editBudget(String cat,int current) async {
    final c=TextEditingController(text:current.toString());
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text('Edit $cat budget'),
      content:TextField(controller:c,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Monthly amount (৳)')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))]));
    if(ok==true){final n=int.tryParse(c.text);if(n!=null&&n>=0){await FinanceDb.instance.setBudget(cat,n);await _load();}}
  }
  Future<void> _addBudget() async {
    final name=TextEditingController(), amount=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('New budget category'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Category name')),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Monthly amount (৳)')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Add'))]));
    final n=int.tryParse(amount.text);
    if(ok==true&&name.text.trim().isNotEmpty&&n!=null&&n>=0){await FinanceDb.instance.setBudget(name.text.trim(),n);await _load();}
  }
}
