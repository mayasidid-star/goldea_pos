import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/db_helper.dart';

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  DateTime _from = DateTime.now().subtract(const Duration(days: 7));
  DateTime _to = DateTime.now();
  List<Map<String, dynamic>> _sales = [];
  double _total = 0;
  bool _loading = false;

  Future<void> _pickFrom() async {
    final res = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (res != null) {
      setState(() => _from = res);
      _loadSales();
    }
  }

  Future<void> _pickTo() async {
    final res = await showDatePicker(
      context: context,
      initialDate: _to,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (res != null) {
      setState(() => _to = res);
      _loadSales();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _loadSales() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.database;
    final fromStr = DateFormat('yyyy-MM-dd').format(_from);
    final toStr = DateFormat('yyyy-MM-dd').format(_to);

    final res = await db.rawQuery(
      '''
      SELECT id, date, net_total 
      FROM sales 
      WHERE date >= ? AND date <= ? || ' 23:59:59'
      ORDER BY date DESC
      ''',
      [fromStr, toStr],
    );

    double total = 0;
    for (final row in res) {
      total += (row['net_total'] as num?)?.toDouble() ?? 0;
    }

    setState(() {
      _sales = res;
      _total = total;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('yyyy-MM-dd');

    return Column(
      children: [
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 16).copyWith(top: 16),
          child: Row(
            children: [
              TextButton.icon(
                onPressed: _pickFrom,
                icon: const Icon(Icons.date_range),
                label: Text('من: ${df.format(_from)}'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: _pickTo,
                icon: const Icon(Icons.date_range),
                label: Text('إلى: ${df.format(_to)}'),
              ),
              const Spacer(),
              Text(
                'إجمالي المبيعات: ${_total.toStringAsFixed(0)}',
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
                    final s = _sales[i];
                    return ListTile(
                      leading: Text('#${s['id']}'),
                      title: Text(
                          'التاريخ: ${s['date']?.toString().substring(0, 16)}'),
                      trailing: Text(
                        (s['net_total'] as num?)?.toDouble().toStringAsFixed(0) ??
                            '0',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    );
                  },
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemCount: _sales.length,
                ),
        ),
      ],
    );
  }
}
