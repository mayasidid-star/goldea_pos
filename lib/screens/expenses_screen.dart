import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/db_helper.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  List<Map<String, dynamic>> _expenses = [];
  bool _loading = false;
  double _total = 0;

  @override
  void initState() {
    super.initState();
    _loadExpenses();
  }

  Future<void> _loadExpenses() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.database;
    final res = await db.query('expenses', orderBy: 'date DESC');
    double total = 0;
    for (final row in res) {
      total += (row['amount'] as num?)?.toDouble() ?? 0;
    }
    setState(() {
      _expenses = res;
      _total = total;
      _loading = false;
    });
  }

  Future<void> _addExpense() async {
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إضافة مصروف'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'الوصف'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amountCtrl,
                decoration: const InputDecoration(labelText: 'القيمة'),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: categoryCtrl,
                decoration: const InputDecoration(labelText: 'التصنيف'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (result == true) {
      final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
      if (amount <= 0) return;
      final db = await DbHelper.instance.database;
      final now = DateTime.now();
      final dateStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(now);
      await db.insert('expenses', {
        'date': dateStr,
        'description': descCtrl.text.trim(),
        'amount': amount,
        'category': categoryCtrl.text.trim(),
      });
      await _loadExpenses();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 16).copyWith(top: 16),
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: _addExpense,
                icon: const Icon(Icons.add),
                label: const Text('إضافة مصروف'),
              ),
              const Spacer(),
              Text(
                'إجمالي المصاريف: ${_total.toStringAsFixed(0)}',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemBuilder: (_, i) {
                    final e = _expenses[i];
                    return ListTile(
                      title: Text(e['description']?.toString() ?? ''),
                      subtitle: Text(
                        '${e['date']?.toString().substring(0, 16)} - ${e['category'] ?? ''}',
                      ),
                      trailing: Text(
                        (e['amount'] as num?)?.toDouble().toStringAsFixed(0) ??
                            '0',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    );
                  },
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemCount: _expenses.length,
                ),
        ),
      ],
    );
  }
}
