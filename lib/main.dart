
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MyFinanceApp(prefs: await SharedPreferences.getInstance()));
}
final money = NumberFormat.currency(locale: 'en', symbol: '৳', decimalDigits: 0);
final dates = DateFormat('dd MMM yyyy');

class Txn {
  final int? id;
  final String kind, title, category, method;
  final int amount;
  final DateTime date;
  Txn({this.id, required this.kind, required this.title, required this.category,
    required this.amount, required this.date, this.method = 'Cash'});
  Map<String,Object?> toMap() => {'id':id,'kind':kind,'title':title,
    'category':category,'amount':amount,'date':date.toIso8601String(),
    'payment_method':method};
  factory Txn.fromMap(Map<String,Object?> m) => Txn(
    id:m['id'] as int?, kind:m['kind'] as String, title:m['title'] as String,
    category:m['category'] as String, amount:m['amount'] as int,
    date:DateTime.parse(m['date'] as String),
    method:(m['payment_method'] as String?) ?? 'Cash');
}

class FinanceDb {
  FinanceDb._();
  static final instance = FinanceDb._();
  Database? _db;
  Future<Database> get db async {
    if (_db != null) return _db!;
    final file = p.join(await getDatabasesPath(), 'my_finance.db');
    _db = await openDatabase(file, version:2,
      onCreate:(d,v) async {
        await d.execute('CREATE TABLE txns(id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, title TEXT NOT NULL, category TEXT NOT NULL, amount INTEGER NOT NULL, date TEXT NOT NULL, payment_method TEXT NOT NULL DEFAULT "Cash")');
        await d.execute('CREATE TABLE budgets(category TEXT PRIMARY KEY, amount INTEGER NOT NULL)');
        const defaults = {'Food':5000,'Family':4000,'University':2500,'Gym':1000,'Personal':2000};
        for(final e in defaults.entries) { await d.insert('budgets',{'category':e.key,'amount':e.value}); }
      },
      onUpgrade:(d,old,v) async {
        if(old < 2) await d.execute('ALTER TABLE txns ADD COLUMN payment_method TEXT NOT NULL DEFAULT "Cash"');
      });
    return _db!;
  }
  Future<List<Txn>> all() async => (await (await db).query('txns',orderBy:'date DESC,id DESC')).map(Txn.fromMap).toList();
  Future<void> add(Txn t) async { await (await db).insert('txns',t.toMap()); }
  Future<void> delete(int id) async { await (await db).delete('txns',where:'id=?',whereArgs:[id]); }
  Future<Map<String,int>> budgets() async {
    final rows=await (await db).query('budgets');
    return {for(final r in rows) r['category'] as String:r['amount'] as int};
  }
  Future<void> saveBudget(String c,int a) async {
    await (await db).insert('budgets',{'category':c,'amount':a},conflictAlgorithm:ConflictAlgorithm.replace);
  }
}

class MyFinanceApp extends StatelessWidget {
  final SharedPreferences prefs;
  const MyFinanceApp({super.key,required this.prefs});
  @override Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,title:'My Finance',
    theme:ThemeData(brightness:Brightness.dark,useMaterial3:true,
      scaffoldBackgroundColor:const Color(0xFF0B1020),
      colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF56D6A3),brightness:Brightness.dark)),
    home:LockGate(prefs:prefs));
}
class LockGate extends StatefulWidget {
  final SharedPreferences prefs;
  const LockGate({super.key,required this.prefs});
  @override State<LockGate> createState()=>_LockGateState();
}
class _LockGateState extends State<LockGate> {
  final pin=TextEditingController();
  bool open=false;
  @override void initState(){super.initState();open=widget.prefs.getString('app_pin')==null;}
  Future<void> fingerprint() async {
    try {
      final ok=await LocalAuthentication().authenticate(localizedReason:'Unlock My Finance',
        options:const AuthenticationOptions(biometricOnly:true));
      if(ok&&mounted)setState(()=>open=true);
    } catch(_){}
  }
  @override Widget build(BuildContext context) {
    if(open)return FinanceHome(prefs:widget.prefs);
    return Scaffold(body:Center(child:Padding(padding:const EdgeInsets.all(24),
      child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.lock,size:48),const SizedBox(height:16),
        TextField(controller:pin,obscureText:true,keyboardType:TextInputType.number,
          decoration:const InputDecoration(labelText:'Enter PIN')),
        FilledButton(onPressed:(){
          if(pin.text==widget.prefs.getString('app_pin'))setState(()=>open=true);
          else ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Wrong PIN')));
        },child:const Text('Unlock')),
        TextButton.icon(onPressed:fingerprint,icon:const Icon(Icons.fingerprint),label:const Text('Fingerprint'))
      ]))));
  }
}

class FinanceHome extends StatefulWidget {
  final SharedPreferences prefs;
  const FinanceHome({super.key,required this.prefs});
  @override State<FinanceHome> createState()=>_FinanceHomeState();
}
class _FinanceHomeState extends State<FinanceHome> {
  int tab=0,salary=16000,deduction=1000,partTime=3000;
  List<Txn> txns=[];
  Map<String,int> budgets={};
  @override void initState(){
    super.initState();
    salary=widget.prefs.getInt('salary')??16000;
    deduction=widget.prefs.getInt('salary_deduction')??1000;
    partTime=widget.prefs.getInt('part_time')??3000;
    load();
  }
  Future<void> load() async {
    final t=await FinanceDb.instance.all(), b=await FinanceDb.instance.budgets();
    if(mounted)setState((){txns=t;budgets=b;});
  }
  int get income=>txns.where((e)=>e.kind=='income').fold(0,(s,e)=>s+e.amount);
  int get expense=>txns.where((e)=>e.kind=='expense').fold(0,(s,e)=>s+e.amount);
  int get saving=>txns.where((e)=>e.kind=='saving').fold(0,(s,e)=>s+e.amount);
  int get balance=>income-expense-saving;
  int get netSalary=>(salary-deduction).clamp(0,salary);
  int get received=>txns.where((e)=>e.kind=='income'&&e.category=='Salary').fold(0,(s,e)=>s+e.amount);
  int get remaining=>netSalary-received;
  int get budgetTotal=>budgets.values.fold(0,(s,e)=>s+e);

  Future<void> salaryAdd() async {
    final amount=TextEditingController(),note=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('Add salary installment'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Received amount (৳)')),
        TextField(controller:note,decoration:const InputDecoration(labelText:'Note / installment name'))]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))]));
    final n=int.tryParse(amount.text.trim());
    if(ok==true&&n!=null&&n>0){
      await FinanceDb.instance.add(Txn(kind:'income',title:note.text.trim().isEmpty?'Salary received':note.text.trim(),
        category:'Salary',amount:n,date:DateTime.now()));
      await load();
    }
  }
  Widget salaryLine(String label,int amount)=>Padding(padding:const EdgeInsets.symmetric(vertical:5),
    child:Row(children:[Expanded(child:Text(label)),Text(money.format(amount),style:const TextStyle(fontWeight:FontWeight.bold))]));
  Future<void> salaryDetails() async {
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,
      builder:(c)=>SafeArea(child:Padding(padding:const EdgeInsets.all(18),
        child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Salary details',style:TextStyle(fontSize:22,fontWeight:FontWeight.bold)),
          salaryLine('Basic salary',salary),salaryLine('Deduction',-deduction),
          const Divider(),salaryLine('Net payable',netSalary),
          salaryLine('Received',received),salaryLine('Remaining',remaining),
          SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()async{Navigator.pop(c);await salaryAdd();},
            icon:const Icon(Icons.add),label:const Text('Add installment'))),
          ...txns.where((e)=>e.kind=='income'&&e.category=='Salary').map((e)=>ListTile(
            title:Text(e.title),subtitle:Text(dates.format(e.date)),trailing:Text(money.format(e.amount))))
        ])))));
  }

  Future<void> addTxn(String kind) async {
    final title=TextEditingController(),amount=TextEditingController();
    final cats=kind=='saving'?['Part-time Savings','Regular Savings','Emergency Fund','Laptop Fund']:
      kind=='income'?['Other Income','Part-time']:
      [...budgets.keys,'Transport','Medical','Shopping','Other'];
    String cat=cats.first,method='Cash';
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,setD)=>AlertDialog(
      title:Text(kind=='expense'?'Add expense':kind=='saving'?'Add savings':'Other income'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,decoration:const InputDecoration(labelText:'Description')),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Amount (৳)')),
        DropdownButtonFormField<String>(value:cat,items:cats.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),
          onChanged:(v)=>setD(()=>cat=v??cat),decoration:const InputDecoration(labelText:'Category')),
        if(kind=='expense')DropdownButtonFormField<String>(value:method,
          items:['Cash','bKash','Bank'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),
          onChanged:(v)=>setD(()=>method=v??method),decoration:const InputDecoration(labelText:'Payment method'))
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save'))])));
    final n=int.tryParse(amount.text.trim());
    if(ok==true&&n!=null&&n>0){
      await FinanceDb.instance.add(Txn(kind:kind,title:title.text.trim().isEmpty?cat:title.text.trim(),
        category:cat,amount:n,date:DateTime.now(),method:method));
      await load();
    }
  }

  Future<void> settings() async {
    final s=TextEditingController(text:'$salary'),d=TextEditingController(text:'$deduction'),
      pt=TextEditingController(text:'$partTime'),pin=TextEditingController(text:widget.prefs.getString('app_pin')??'');
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(title:const Text('Settings'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:s,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Basic monthly salary')),
        TextField(controller:d,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Monthly deduction')),
        TextField(controller:pt,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Part-time income plan')),
        TextField(controller:pin,keyboardType:TextInputType.number,obscureText:true,maxLength:6,
          decoration:const InputDecoration(labelText:'PIN (blank disables lock)'))
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
        FilledButton(onPressed:()async{
          final sv=int.tryParse(s.text)??salary,dv=int.tryParse(d.text)??deduction,pv=int.tryParse(pt.text)??partTime;
          await widget.prefs.setInt('salary',sv);await widget.prefs.setInt('salary_deduction',dv);await widget.prefs.setInt('part_time',pv);
          if(pin.text.trim().isEmpty)await widget.prefs.remove('app_pin');
          else if(pin.text.trim().length>=4)await widget.prefs.setString('app_pin',pin.text.trim());
          if(mounted)setState((){salary=sv;deduction=dv;partTime=pv;});
          if(c.mounted)Navigator.pop(c);
        },child:const Text('Save'))]));
  }

  @override Widget build(BuildContext context) {
    final pages=[dashboard(),activity(),budgetPage()];
    return Scaffold(appBar:AppBar(title:const Text('My Finance'),actions:[
      IconButton(onPressed:salaryDetails,tooltip:'Salary',icon:const Icon(Icons.account_balance_wallet_outlined)),
      IconButton(onPressed:settings,icon:const Icon(Icons.settings_outlined))]),
      body:pages[tab],
      floatingActionButton:tab==1?FloatingActionButton(onPressed:()=>addTxn('expense'),child:const Icon(Icons.add)):null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),
        destinations:const[
          NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'Overview'),
          NavigationDestination(icon:Icon(Icons.receipt_long_outlined),label:'Activity'),
          NavigationDestination(icon:Icon(Icons.pie_chart_outline),label:'Budget')]));
  }

  Widget dashboard()=>RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
    Card(child:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('CURRENT BALANCE'),Text(money.format(balance),style:const TextStyle(fontSize:30,fontWeight:FontWeight.bold)),
      Text('Net monthly salary: ${money.format(netSalary)}')
    ]))),
    Row(children:[Expanded(child:stat('Income',income)),Expanded(child:stat('Expenses',expense))]),
    Row(children:[Expanded(child:stat('Savings',saving)),Expanded(child:stat('Balance',balance))]),
    Card(child:ListTile(title:const Text('Salary installments'),
      subtitle:Text('Received ${money.format(received)} • Remaining ${money.format(remaining)}'),
      trailing:const Icon(Icons.chevron_right),onTap:salaryDetails)),
    const Text('Monthly plan',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    salaryLine('Basic salary',salary),salaryLine('Deduction',-deduction),
    salaryLine('Net salary',netSalary),salaryLine('Part-time plan',partTime),
    salaryLine('Planned expenses',budgetTotal),
    const SizedBox(height:12),const Text('Quick actions',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    Wrap(spacing:8,children:[
      ActionChip(label:const Text('Salary'),onPressed:salaryDetails),
      ActionChip(label:const Text('Expense'),onPressed:()=>addTxn('expense')),
      ActionChip(label:const Text('Savings'),onPressed:()=>addTxn('saving')),
      ActionChip(label:const Text('Other income'),onPressed:()=>addTxn('income'))]),
    const SizedBox(height:12),const Text('Recent activity',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...txns.take(5).map(txnTile)
  ]));
  Widget stat(String label,int amount)=>Card(child:Padding(padding:const EdgeInsets.all(12),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(money.format(amount)),Text(label)])));
  Widget activity()=>ListView(padding:const EdgeInsets.all(12),children:[
    const Text('Activity history',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    ...txns.map(txnTile)]);
  Widget txnTile(Txn t)=>Card(child:ListTile(
    title:Text(t.title),subtitle:Text('${t.category} • ${dates.format(t.date)}${t.kind=='expense'?' • ${t.method}':''}'),
    trailing:Row(mainAxisSize:MainAxisSize.min,children:[
      Text('${t.kind=='expense'?'-':'+'}${money.format(t.amount)}'),
      PopupMenuButton<String>(onSelected:(v)async{if(v=='delete'&&t.id!=null){await FinanceDb.instance.delete(t.id!);await load();}},
        itemBuilder:(_)=>const[PopupMenuItem(value:'delete',child:Text('Delete'))])
    ])));
  Widget budgetPage()=>ListView(padding:const EdgeInsets.all(12),children:[
    Text('Monthly budget • ${money.format(budgetTotal)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
    ...budgets.entries.map((e){
      final spent=txns.where((t)=>t.kind=='expense'&&t.category==e.key&&t.date.month==DateTime.now().month&&t.date.year==DateTime.now().year).fold(0,(s,t)=>s+t.amount);
      final ratio=e.value==0?0.0:(spent/e.value).clamp(0.0,1.0).toDouble();
      return Card(child:ListTile(title:Text(e.key),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('${money.format(spent)} spent / ${money.format(e.value)}'),LinearProgressIndicator(value:ratio)]),
        trailing:IconButton(icon:const Icon(Icons.edit),onPressed:()=>editBudget(e.key,e.value))));
    }),
    OutlinedButton.icon(onPressed:addBudget,icon:const Icon(Icons.add),label:const Text('Add budget category'))
  ]);
  Future<void> editBudget(String cat,int current) async {
    final c=TextEditingController(text:'$current');
    final ok=await showDialog<bool>(context:context,builder:(x)=>AlertDialog(title:Text('Edit $cat'),
      content:TextField(controller:c,keyboardType:TextInputType.number),
      actions:[TextButton(onPressed:()=>Navigator.pop(x,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(x,true),child:const Text('Save'))]));
    final n=int.tryParse(c.text);
    if(ok==true&&n!=null&&n>=0){await FinanceDb.instance.saveBudget(cat,n);await load();}
  }
  Future<void> addBudget() async {
    final name=TextEditingController(),amount=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(x)=>AlertDialog(title:const Text('New budget'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Category')),
        TextField(controller:amount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Monthly amount'))]),
      actions:[TextButton(onPressed:()=>Navigator.pop(x,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(x,true),child:const Text('Add'))]));
    final n=int.tryParse(amount.text);
    if(ok==true&&name.text.trim().isNotEmpty&&n!=null&&n>=0){await FinanceDb.instance.saveBudget(name.text.trim(),n);await load();}
  }
}
