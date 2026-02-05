// main.dart
//
// A single-file Flutter Personal Finance / Expense Tracker app.
//
// Features:
// ✅ Track daily expenses (add / edit / delete)
// ✅ Control spending (monthly budget + status warning)
// ✅ Save money (monthly saving goal tracker)
// ✅ Understand where money goes (category breakdown + simple bar chart)
// ✅ Offline persistence using shared_preferences
// ✅ Export CSV (copies to clipboard)
//
// NOTE: You must add this dependency in pubspec.yaml:
//
// dependencies:
//   flutter:
//     sdk: flutter
//   shared_preferences: ^2.2.3
//
// Then run: flutter pub get
//
// Run: flutter run

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const ExpenseTrackerApp());
}

class ExpenseTrackerApp extends StatelessWidget {
  const ExpenseTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Expense Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF6EA8FE),
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B1020),
        cardTheme: CardThemeData(
          elevation: 0,
          color: const Color(0xFF121A33).withOpacity(0.65),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0A0E1E).withOpacity(0.75),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------------------
// Models
// ---------------------------

class Expense {
  final String id;
  final DateTime date;
  final double amount;
  final String category;
  final String note;

  Expense({
    required this.id,
    required this.date,
    required this.amount,
    required this.category,
    required this.note,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'amount': amount,
    'category': category,
    'note': note,
  };

  static Expense fromJson(Map<String, dynamic> j) => Expense(
    id: (j['id'] ?? '') as String,
    date: DateTime.parse((j['date'] ?? DateTime.now().toIso8601String()) as String),
    amount: (j['amount'] as num?)?.toDouble() ?? 0.0,
    category: (j['category'] ?? 'Other') as String,
    note: (j['note'] ?? '') as String,
  );

  Expense copyWith({
    DateTime? date,
    double? amount,
    String? category,
    String? note,
  }) {
    return Expense(
      id: id,
      date: date ?? this.date,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      note: note ?? this.note,
    );
  }
}

class SettingsModel {
  final double monthlyBudget;
  final double savingGoal;

  const SettingsModel({
    required this.monthlyBudget,
    required this.savingGoal,
  });

  Map<String, dynamic> toJson() => {
    'monthlyBudget': monthlyBudget,
    'savingGoal': savingGoal,
  };

  static SettingsModel fromJson(Map<String, dynamic> j) => SettingsModel(
    monthlyBudget: (j['monthlyBudget'] as num?)?.toDouble() ?? 0.0,
    savingGoal: (j['savingGoal'] as num?)?.toDouble() ?? 0.0,
  );

  SettingsModel copyWith({double? monthlyBudget, double? savingGoal}) => SettingsModel(
    monthlyBudget: monthlyBudget ?? this.monthlyBudget,
    savingGoal: savingGoal ?? this.savingGoal,
  );

  static const SettingsModel empty = SettingsModel(monthlyBudget: 0.0, savingGoal: 0.0);
}

// ---------------------------
// Storage (SharedPreferences)
// ---------------------------

class Storage {
  static const _kExpenses = 'pf_expenses_v1';
  static const _kSettings = 'pf_settings_v1';

  static Future<List<Expense>> loadExpenses() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kExpenses);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List).cast<dynamic>();
      return list.map((e) => Expense.fromJson((e as Map).cast<String, dynamic>())).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveExpenses(List<Expense> expenses) async {
    final sp = await SharedPreferences.getInstance();
    final raw = jsonEncode(expenses.map((e) => e.toJson()).toList());
    await sp.setString(_kExpenses, raw);
  }

  static Future<SettingsModel> loadSettings() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kSettings);
    if (raw == null || raw.trim().isEmpty) return SettingsModel.empty;
    try {
      return SettingsModel.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return SettingsModel.empty;
    }
  }

  static Future<void> saveSettings(SettingsModel s) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kSettings, jsonEncode(s.toJson()));
  }

  static Future<void> wipeAll() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kExpenses);
    await sp.remove(_kSettings);
  }
}

// ---------------------------
// Home Screen
// ---------------------------

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const categories = <String>[
    'Food',
    'Transport',
    'Shopping',
    'Bills',
    'Health',
    'Education',
    'Entertainment',
    'Savings',
    'Other',
  ];

  final _scaffoldKey = GlobalKey<ScaffoldMessengerState>();

  List<Expense> _expenses = [];
  SettingsModel _settings = SettingsModel.empty;

  // Filters
  late DateTime _selectedMonth; // first day of month
  String _search = '';

  // Form controllers
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  String _category = categories.first;
  String? _editingId;

  // Settings controllers
  final _budgetCtrl = TextEditingController();
  final _savingGoalCtrl = TextEditingController();

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _date = now;
    _load();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _budgetCtrl.dispose();
    _savingGoalCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final ex = await Storage.loadExpenses();
    final s = await Storage.loadSettings();
    ex.sort((a, b) => b.date.compareTo(a.date));
    setState(() {
      _expenses = ex;
      _settings = s;
      _budgetCtrl.text = s.monthlyBudget > 0 ? s.monthlyBudget.toStringAsFixed(2) : '';
      _savingGoalCtrl.text = s.savingGoal > 0 ? s.savingGoal.toStringAsFixed(2) : '';
      _loading = false;
    });
  }

  void _snack(String msg) {
    _scaffoldKey.currentState?.showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  String _uid() => '${DateTime.now().microsecondsSinceEpoch}${math.Random().nextInt(9999)}';

  bool _isInSelectedMonth(DateTime d) => d.year == _selectedMonth.year && d.month == _selectedMonth.month;

  List<Expense> get _filtered {
    final q = _search.trim().toLowerCase();
    final month = _selectedMonth;
    return _expenses.where((e) {
      if (e.date.year != month.year || e.date.month != month.month) return false;
      if (q.isEmpty) return true;
      final hay = '${e.category} ${e.note}'.toLowerCase();
      return hay.contains(q);
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  double get _spentThisMonth {
    return _expenses
        .where((e) => _isInSelectedMonth(e.date) && e.category.toLowerCase() != 'savings')
        .fold(0.0, (s, e) => s + e.amount);
  }

  double get _savingsThisMonth {
    return _expenses.where((e) => _isInSelectedMonth(e.date) && e.category == 'Savings').fold(0.0, (s, e) => s + e.amount);
  }

  int get _daysInMonth => DateUtils.getDaysInMonth(_selectedMonth.year, _selectedMonth.month);

  int get _dayOfMonthToday {
    final now = DateTime.now();
    if (now.year == _selectedMonth.year && now.month == _selectedMonth.month) return now.day;
    // If viewing a past/future month, use full month for "daily average" clarity
    return _daysInMonth;
  }

  double get _dailyAvg {
    final days = math.max(1, _dayOfMonthToday);
    return _spentThisMonth / days;
  }

  Map<String, double> get _categoryTotals {
    final map = <String, double>{};
    for (final e in _expenses.where((e) => _isInSelectedMonth(e.date))) {
      map[e.category] = (map[e.category] ?? 0) + e.amount;
    }
    return map;
  }

  ({String name, double value}) get _topCategory {
    final totals = _categoryTotals;
    if (totals.isEmpty) return (name: '—', value: 0.0);
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return (name: entries.first.key, value: entries.first.value);
  }

  String get _monthLabel {
    const months = [
      'January','February','March','April','May','June','July','August','September','October','November','December'
    ];
    return '${months[_selectedMonth.month - 1]} ${_selectedMonth.year}';
  }

  Color _statusColor() {
    final budget = _settings.monthlyBudget;
    if (budget <= 0) return Colors.blueGrey;
    final spent = _spentThisMonth;
    if (spent <= budget * 0.85) return const Color(0xFF9BE7B7); // ok-ish
    if (spent <= budget) return const Color(0xFFFFD17A); // warn
    return const Color(0xFFFF8E8E); // over
  }

  String _statusText() {
    final budget = _settings.monthlyBudget;
    if (budget <= 0) return 'Set a monthly budget to get alerts.';
    final spent = _spentThisMonth;
    final remaining = budget - spent;
    if (remaining >= 0) {
      final pct = (spent / budget) * 100;
      if (pct < 85) return 'On track. You used ${pct.toStringAsFixed(0)}% of your budget.';
      return 'Careful: ${pct.toStringAsFixed(0)}% of budget used.';
    } else {
      return 'Over budget by ${_money((-remaining))}.';
    }
  }

  String _money(double v) => '\$${v.toStringAsFixed(2)}';

  // ---------------------------
  // Actions
  // ---------------------------

  Future<void> _addOrUpdate() async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    if (amt <= 0) {
      _snack('Amount must be greater than 0.');
      return;
    }
    final note = _noteCtrl.text.trim();

    setState(() {
      if (_editingId == null) {
        _expenses.add(Expense(
          id: _uid(),
          date: _date,
          amount: amt,
          category: _category,
          note: note,
        ));
      } else {
        final idx = _expenses.indexWhere((e) => e.id == _editingId);
        if (idx >= 0) {
          _expenses[idx] = _expenses[idx].copyWith(
            date: _date,
            amount: amt,
            category: _category,
            note: note,
          );
        }
      }
      _expenses.sort((a, b) => b.date.compareTo(a.date));
    });

    await Storage.saveExpenses(_expenses);

    _clearForm();
    _snack(_editingId == null ? 'Expense added.' : 'Expense updated.');
    setState(() => _editingId = null);
  }

  void _clearForm() {
    setState(() {
      _amountCtrl.clear();
      _noteCtrl.clear();
      _date = DateTime.now();
      _category = categories.first;
      _editingId = null;
    });
  }

  Future<void> _deleteExpense(Expense e) async {
    setState(() => _expenses.removeWhere((x) => x.id == e.id));
    await Storage.saveExpenses(_expenses);
    _snack('Deleted.');
  }

  void _startEdit(Expense e) {
    setState(() {
      _editingId = e.id;
      _date = e.date;
      _amountCtrl.text = e.amount.toStringAsFixed(2);
      _category = e.category;
      _noteCtrl.text = e.note;
    });
  }

  Future<void> _saveSettings() async {
    final b = double.tryParse(_budgetCtrl.text.trim()) ?? 0.0;
    final g = double.tryParse(_savingGoalCtrl.text.trim()) ?? 0.0;

    setState(() => _settings = _settings.copyWith(monthlyBudget: math.max(0, b), savingGoal: math.max(0, g)));
    await Storage.saveSettings(_settings);
    _snack('Settings saved.');
  }

  Future<void> _resetSettings() async {
    setState(() {
      _settings = SettingsModel.empty;
      _budgetCtrl.clear();
      _savingGoalCtrl.clear();
    });
    await Storage.saveSettings(_settings);
    _snack('Settings reset.');
  }

  Future<void> _exportCsvToClipboard() async {
    final rows = <List<String>>[
      ['date', 'amount', 'category', 'note'],
      ..._filtered.map((e) => [
        _fmtDate(e.date),
        e.amount.toStringAsFixed(2),
        e.category,
        e.note.replaceAll('\n', ' ').replaceAll('\r', ' '),
      ])
    ];

    String esc(String s) {
      final needs = s.contains(',') || s.contains('"') || s.contains('\n');
      if (!needs) return s;
      return '"${s.replaceAll('"', '""')}"';
    }

    final csv = rows.map((r) => r.map(esc).join(',')).join('\n');
    await Clipboard.setData(ClipboardData(text: csv));
    _snack('CSV copied to clipboard (filtered month).');
  }

  Future<void> _wipeAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wipe all data?'),
        content: const Text('This will delete all expenses and settings stored on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Wipe'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    await Storage.wipeAll();
    setState(() {
      _expenses = [];
      _settings = SettingsModel.empty;
      _budgetCtrl.clear();
      _savingGoalCtrl.clear();
      _search = '';
      final now = DateTime.now();
      _selectedMonth = DateTime(now.year, now.month, 1);
      _clearForm();
    });
    _snack('All data wiped.');
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickMonth() async {
    // Simple month picker using a dialog (no extra packages).
    final now = DateTime.now();
    int year = _selectedMonth.year;
    int month = _selectedMonth.month;

    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Select Month'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => setLocal(() => year = year - 1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Center(child: Text('$year', style: const TextStyle(fontWeight: FontWeight.w700))),
                      ),
                      IconButton(
                        onPressed: () => setLocal(() => year = year + 1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(12, (i) {
                      final m = i + 1;
                      final isSel = m == month;
                      return ChoiceChip(
                        label: Text(_shortMonth(m)),
                        selected: isSel,
                        onSelected: (_) => setLocal(() => month = m),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),
                  Text('Tip: Tap a month then OK.', style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 12)),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, DateTime(year, month, 1)),
                  child: const Text('OK'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, DateTime(now.year, now.month, 1)),
                  child: const Text('This Month'),
                ),
              ],
            );
          },
        );
      },
    );

    if (picked != null) setState(() => _selectedMonth = picked);
  }

  String _shortMonth(int m) {
    const arr = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return arr[m - 1];
  }

  String _fmtDate(DateTime d) {
    String two(int x) => x.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  // ---------------------------
  // UI
  // ---------------------------

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final spent = _spentThisMonth;
    final savings = _savingsThisMonth;
    final budget = _settings.monthlyBudget;
    final savingGoal = _settings.savingGoal;

    final remaining = budget > 0 ? (budget - spent) : 0.0;

    final top = _topCategory;

    return ScaffoldMessenger(
      key: _scaffoldKey,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Expense Tracker'),
          actions: [
            IconButton(
              tooltip: 'Export CSV (copy to clipboard)',
              onPressed: _loading ? null : _exportCsvToClipboard,
              icon: const Icon(Icons.download),
            ),
            IconButton(
              tooltip: 'Wipe all data',
              onPressed: _loading ? null : _wipeAll,
              icon: const Icon(Icons.delete_forever),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 980;
            return Padding(
              padding: const EdgeInsets.all(14),
              child: wide
                  ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildLeft(filtered)),
                  const SizedBox(width: 14),
                  SizedBox(width: 420, child: _buildRight(spent, remaining, top, savings, budget, savingGoal)),
                ],
              )
                  : ListView(
                children: [
                  _buildLeft(filtered),
                  const SizedBox(height: 14),
                  _buildRight(spent, remaining, top, savings, budget, savingGoal),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLeft(List<Expense> filtered) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_editingId == null ? 'Add Expense' : 'Edit Expense', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),

            // Form
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _field(
                  label: 'Date',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickDate,
                    child: InputDecorator(
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.event)),
                      child: Text(_fmtDate(_date)),
                    ),
                  ),
                ),
                _field(
                  label: 'Amount',
                  width: 180,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.attach_money), hintText: '0.00'),
                  ),
                ),
                _field(
                  label: 'Category',
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                    onChanged: (v) => setState(() => _category = v ?? categories.first),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.category)),
                  ),
                ),
                _field(
                  label: 'Note (optional)',
                  width: 320,
                  child: TextField(
                    controller: _noteCtrl,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.notes), hintText: 'e.g., lunch, taxi, bill'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _addOrUpdate,
                    icon: Icon(_editingId == null ? Icons.add : Icons.save),
                    label: Text(_editingId == null ? 'Add Expense' : 'Save Changes'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _clearForm,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Clear Form'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),
            Divider(color: Colors.white.withOpacity(0.10)),
            const SizedBox(height: 6),

            // Filters
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 220,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickMonth,
                    child: InputDecorator(
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.calendar_month)),
                      child: Text(_monthLabel),
                    ),
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search category or note...'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            _buildList(filtered),
          ],
        ),
      ),
    );
  }

  Widget _buildRight(
      double spent,
      double remaining,
      ({String name, double value}) top,
      double savings,
      double budget,
      double savingGoal,
      ) {
    final statusColor = _statusColor();
    final statusText = _statusText();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Insights', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),

            // KPIs
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.55,
              children: [
                _kpi('This Month Spent', _money(spent), _monthLabel),
                _kpi(
                  'Budget Remaining',
                  budget <= 0 ? '—' : _money(remaining),
                  budget <= 0 ? 'Set a budget' : (remaining >= 0 ? 'Left to spend' : 'Over budget'),
                ),
                _kpi('Daily Average', _money(_dailyAvg), 'month-to-date'),
                _kpi('Top Category', top.name, top.name == '—' ? '—' : _money(top.value)),
              ],
            ),

            const SizedBox(height: 12),

            // Settings
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _budgetCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Monthly Budget', prefixIcon: Icon(Icons.wallet)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _savingGoalCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Monthly Saving Goal', prefixIcon: Icon(Icons.savings)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saveSettings,
                    icon: const Icon(Icons.save),
                    label: const Text('Save Settings'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _resetSettings,
                    icon: const Icon(Icons.restore),
                    label: const Text('Reset'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withOpacity(0.10)),
                color: Colors.white.withOpacity(0.04),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: statusColor),
                  const SizedBox(width: 10),
                  Expanded(child: Text(statusText)),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Savings progress
            if (savingGoal > 0) ...[
              Text('Savings Progress (this month)', style: TextStyle(color: Colors.white.withOpacity(0.90))),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 12,
                  value: (savings / savingGoal).clamp(0.0, 1.0),
                  backgroundColor: Colors.white.withOpacity(0.10),
                ),
              ),
              const SizedBox(height: 6),
              Text('${_money(savings)} saved of ${_money(savingGoal)} goal', style: TextStyle(color: Colors.white.withOpacity(0.70))),
              const SizedBox(height: 14),
            ],

            Text('Category Breakdown (selected month)', style: TextStyle(color: Colors.white.withOpacity(0.90))),
            const SizedBox(height: 10),
            SizedBox(
              height: 240,
              child: CategoryBarChart(data: _categoryTotals),
            ),
            const SizedBox(height: 10),
            Text(
              'Tip: to save money, reduce spending in your top category first.',
              style: TextStyle(color: Colors.white.withOpacity(0.70), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<Expense> filtered) {
    if (filtered.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'No expenses for $_monthLabel.\nAdd one above to start tracking.',
          style: TextStyle(color: Colors.white.withOpacity(0.65)),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final e = filtered[i];
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withOpacity(0.10)),
            color: Colors.white.withOpacity(0.03),
          ),
          child: ListTile(
            title: Text('${e.category} • ${_money(e.amount)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${_fmtDate(e.date)}${e.note.isNotEmpty ? ' • ${e.note}' : ''}',
                style: TextStyle(color: Colors.white.withOpacity(0.70))),
            trailing: Wrap(
              spacing: 8,
              children: [
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () => _startEdit(e),
                  icon: const Icon(Icons.edit),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _deleteExpense(e),
                  icon: const Icon(Icons.delete),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _field({required String label, required Widget child, double? width}) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 12)),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _kpi(String label, String value, String hint) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.10)),
        color: Colors.white.withOpacity(0.03),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 12)),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const Spacer(),
          Text(hint, style: TextStyle(color: Colors.white.withOpacity(0.60), fontSize: 12)),
        ],
      ),
    );
  }
}

// ---------------------------
// Simple Category Bar Chart
// ---------------------------

class CategoryBarChart extends StatelessWidget {
  final Map<String, double> data;
  const CategoryBarChart({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (entries.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.10)),
          color: Colors.white.withOpacity(0.02),
        ),
        alignment: Alignment.center,
        child: Text('No data for this month.', style: TextStyle(color: Colors.white.withOpacity(0.65))),
      );
    }

    return CustomPaint(
      painter: _BarPainter(entries: entries, color: Theme.of(context).colorScheme.primary),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.10)),
          color: Colors.white.withOpacity(0.02),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final List<MapEntry<String, double>> entries;
  final Color color;

  _BarPainter({required this.entries, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final pad = 14.0;
    final left = pad;
    final top = pad;
    final right = size.width - pad;
    final bottom = size.height - pad;

    final bg = Paint()..color = const Color(0xFFFFFFFF).withOpacity(0.03);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(left, top, right, bottom), const Radius.circular(12)),
      bg,
    );

    final maxVal = entries.map((e) => e.value).fold<double>(0.0, (m, v) => math.max(m, v));
    if (maxVal <= 0) return;

    final barPaint = Paint()..color = color.withOpacity(0.55);
    final textStyle = TextStyle(color: const Color(0xFFFFFFFF).withOpacity(0.80), fontSize: 11, fontWeight: FontWeight.w600);
    final labelStyle = TextStyle(color: const Color(0xFFFFFFFF).withOpacity(0.70), fontSize: 10);

    // Layout
    final count = math.min(entries.length, 7); // show top 7 for readability
    final shown = entries.take(count).toList();
    final rowH = (bottom - top) / (count);
    final barH = rowH * 0.42;

    for (int i = 0; i < shown.length; i++) {
      final e = shown[i];
      final yMid = top + rowH * i + rowH / 2;

      final barW = (right - left) * (e.value / maxVal) * 0.88;
      final barRect = Rect.fromLTWH(left + 90, yMid - barH / 2, math.max(6, barW), barH);
      canvas.drawRRect(RRect.fromRectAndRadius(barRect, const Radius.circular(10)), barPaint);

      // Category label
      _drawText(canvas, Offset(left, yMid - 8), e.key, labelStyle, maxWidth: 86);

      // Value
      _drawText(canvas, Offset(right - 86, yMid - 8), '\$${e.value.toStringAsFixed(2)}', textStyle, maxWidth: 86, alignRight: true);
    }
  }

  void _drawText(Canvas canvas, Offset offset, String text, TextStyle style, {double? maxWidth, bool alignRight = false}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);

    final dx = alignRight ? offset.dx - tp.width : offset.dx;
    tp.paint(canvas, Offset(dx, offset.dy));
  }

  @override
  bool shouldRepaint(covariant _BarPainter oldDelegate) {
    return oldDelegate.entries != entries || oldDelegate.color != color;
  }
}














