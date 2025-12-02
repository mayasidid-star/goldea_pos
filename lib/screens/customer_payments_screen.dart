import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/db_helper.dart';
import '../models/customer_payment.dart';

class CustomerPaymentsScreen extends StatefulWidget {
  final String customerName;

  const CustomerPaymentsScreen({
    super.key,
    required this.customerName,
  });

  @override
  State<CustomerPaymentsScreen> createState() =>
      _CustomerPaymentsScreenState();
}

class _CustomerPaymentsScreenState extends State<CustomerPaymentsScreen> {
  bool _loading = false;
  String? _error;

  // بيانات الكشف
  double _totalCredit = 0;     // إجمالي الفواتير الآجلة
  double _totalPaid = 0;       // إجمالي المدفوعات
  double _previousBalance = 0; // رصيد سابق (قبل فترة التصفية إن وُجد)
  double _currentBalance = 0;  // الرصيد المتبقي

  // الفلترة والبحث
  DateTimeRange? _dateRange;
  final TextEditingController _searchCtrl = TextEditingController();

  List<CustomerPayment> _allPayments = [];
  List<CustomerPayment> _visiblePayments = [];

  @override
  void initState() {
    super.initState();
    _loadStatement();
  }

  // ==========================
  //  تحميل بيانات الكشف
  // ==========================
  Future<void> _loadStatement() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final db = await DbHelper.instance.database;

      // 1) إجمالي الفواتير الآجلة لهذا العميل
      final salesRes = await db.rawQuery(
        '''
        SELECT SUM(net_total) AS total
        FROM sales
        WHERE customer_name = ? AND payment_type = 'Credit'
        ''',
        [widget.customerName],
      );

      final totalCredit =
          (salesRes.first['total'] as num?)?.toDouble() ?? 0.0;

      // 2) جميع المدفوعات من جدول customer_payments
      final paymentsRes = await db.query(
        'customer_payments',
        where: 'customer_name = ?',
        whereArgs: [widget.customerName],
        orderBy: 'date ASC',
      );

      final payments = paymentsRes.map((e) {
        final rawDate = e['date'] as String;
        final parsedDate = DateTime.tryParse(rawDate) ?? DateTime.now();
        return CustomerPayment(
          id: e['id'] as int?,
          customerName: e['customer_name'] as String,
          amount: (e['amount'] as num).toDouble(),
          date: parsedDate,
          note: e['note'] as String?,
        );
      }).toList();

      // 3) المجموع الكلي للمدفوعات
      final totalPaid = payments.fold<double>(
        0,
        (sum, p) => sum + p.amount,
      );

      // 4) رصيد متبقي
      final balance = totalCredit - totalPaid;

      // 5) تطبيق الفلاتر (تاريخ + بحث)
      final filtered = _applyFiltersOnList(payments);

      setState(() {
        _totalCredit = totalCredit;
        _totalPaid = totalPaid;
        _currentBalance = balance;
        _previousBalance = 0; // ممكن نطوّرها لاحقاً مع Range
        _allPayments = payments;
        _visiblePayments = filtered;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'حدث خطأ أثناء تحميل كشف الحساب';
        _loading = false;
      });
    }
  }

  // تطبيق فلترة التاريخ والبحث على القائمة
  List<CustomerPayment> _applyFiltersOnList(List<CustomerPayment> source) {
    String q = _searchCtrl.text.trim().toLowerCase();

    return source.where((p) {
      // فلتر التاريخ
      if (_dateRange != null) {
        if (p.date.isBefore(_dateRange!.start) ||
            p.date.isAfter(_dateRange!.end)) {
          return false;
        }
      }

      // فلتر البحث (على المبلغ أو الملاحظة)
      if (q.isNotEmpty) {
        final amountText = p.amount.toString();
        final noteText = (p.note ?? '').toLowerCase();
        if (!amountText.contains(q) && !noteText.contains(q)) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  void _reapplyFilters() {
    setState(() {
      _visiblePayments = _applyFiltersOnList(_allPayments);
    });
  }

  // ==========================
  //  إضافة / تعديل دفعة
  // ==========================
  Future<void> _addOrEditPayment({CustomerPayment? existing}) async {
    final amountCtrl = TextEditingController(
      text: existing != null ? existing.amount.toString() : '',
    );
    final noteCtrl = TextEditingController(
      text: existing?.note ?? '',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(existing == null
            ? 'إضافة دفعة – ${widget.customerName}'
            : 'تعديل دفعة – ${widget.customerName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'المبلغ',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
              ),
            ),
          ],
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

    if (ok != true) return;

    final amount = double.tryParse(amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء إدخال مبلغ صحيح')),
      );
      return;
    }

    final db = await DbHelper.instance.database;

    if (existing == null) {
      // إضافة دفعة جديدة
      await db.insert('customer_payments', {
        'customer_name': widget.customerName,
        'amount': amount,
        'date': DateTime.now().toIso8601String(),
        'note': noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
      });
    } else {
      // تعديل دفعة موجودة
      await db.update(
        'customer_payments',
        {
          'amount': amount,
          'note': noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
        },
        where: 'id = ?',
        whereArgs: [existing.id],
      );
    }

    await _loadStatement();
  }

  // حذف دفعة
  Future<void> _deletePayment(int id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف دفعة'),
        content: const Text('هل أنت متأكد من حذف هذه الدفعة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final db = await DbHelper.instance.database;
    await db.delete(
      'customer_payments',
      where: 'id = ?',
      whereArgs: [id],
    );

    await _loadStatement();
  }

  // اختيار فترة تاريخ
  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final lastMonth = now.subtract(const Duration(days: 30));

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _dateRange ??
          DateTimeRange(
            start: lastMonth,
            end: now,
          ),
    );

    if (picked == null) return;

    setState(() {
      _dateRange = picked;
      _visiblePayments = _applyFiltersOnList(_allPayments);
    });
  }

  // تنسيق التاريخ
  String _formatDate(DateTime d) {
    return DateFormat('yyyy-MM-dd  HH:mm').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final balanceColor =
        _currentBalance > 0 ? Colors.red.shade700 : Colors.green.shade700;

    return Scaffold(
      appBar: AppBar(
        title: Text('كشف حساب – ${widget.customerName}'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addOrEditPayment(),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : Column(
                  children: [
                    // شريط الفلاتر والبحث
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                labelText: 'بحث في المبلغ أو الملاحظة',
                              ),
                              onChanged: (_) => _reapplyFilters(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'تصفية بالتاريخ',
                            onPressed: _pickDateRange,
                            icon: const Icon(Icons.filter_alt),
                          ),
                          if (_dateRange != null)
                            IconButton(
                              tooltip: 'مسح التصفية',
                              onPressed: () {
                                setState(() {
                                  _dateRange = null;
                                  _visiblePayments =
                                      _applyFiltersOnList(_allPayments);
                                });
                              },
                              icon: const Icon(Icons.close),
                            ),
                        ],
                      ),
                    ),

                    // كروت الملخص
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: _SummaryCard(
                              title: 'إجمالي الفواتير الآجلة',
                              value: _totalCredit,
                              color: Colors.blueGrey.shade700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _SummaryCard(
                              title: 'إجمالي المدفوعات',
                              value: _totalPaid,
                              color: Colors.green.shade700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _SummaryCard(
                              title: 'الرصيد المتبقي',
                              value: _currentBalance,
                              color: balanceColor,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // قائمة الدفعات
                    Expanded(
                      child: _visiblePayments.isEmpty
                          ? const Center(
                              child: Text('لا توجد مدفوعات مطابقة'),
                            )
                          : ListView.builder(
                              itemCount: _visiblePayments.length,
                              itemBuilder: (_, i) {
                                final p = _visiblePayments[i];
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      radius: 20,
                                      backgroundColor:
                                          Colors.green.shade100,
                                      child: Icon(
                                        Icons.check,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                    title: Text(
                                      '${p.amount.toStringAsFixed(0)} دينار',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _formatDate(p.date),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        if ((p.note ?? '').isNotEmpty)
                                          Text(
                                            p.note!,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.black54,
                                            ),
                                          ),
                                      ],
                                    ),
                                    onTap: () =>
                                        _addOrEditPayment(existing: p),
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.delete,
                                        color: Colors.red,
                                      ),
                                      onPressed: () =>
                                          _deletePayment(p.id!),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}

// ==========================
//  كارت ملخّص صغير
// ==========================
class _SummaryCard extends StatelessWidget {
  final String title;
  final double value;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            blurRadius: 6,
            offset: Offset(0, 2),
            color: Colors.black12,
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value.toStringAsFixed(0),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
