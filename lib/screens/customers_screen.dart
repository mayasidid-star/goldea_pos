import 'package:flutter/material.dart';
import '../core/db_helper.dart';
import '../models/customer.dart';
import 'customer_payments_screen.dart';


class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Customer> _customers = [];
  List<Customer> _filteredCustomers = [];
  bool _loading = false;

  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    setState(() => _loading = true);

    final db = await DbHelper.instance.database;
    final res = await db.query('customers', orderBy: 'name ASC');

    setState(() {
      _customers = res.map((e) => Customer.fromMap(e)).toList();
      _filteredCustomers = _customers;
      _loading = false;
    });
  }

  void _applyFilter() {
    final q = _searchCtrl.text.trim().toLowerCase();
    setState(() {
      _filteredCustomers = q.isEmpty
          ? _customers
          : _customers.where((c) {
              return c.name.toLowerCase().contains(q) ||
                  c.phone.toLowerCase().contains(q);
            }).toList();
    });
  }

  Future<void> _addCustomer() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addrCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إضافة عميل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم')),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'الهاتف')),
            TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final db = await DbHelper.instance.database;
      await db.insert('customers', {
        'name': nameCtrl.text.trim(),
        'phone': phoneCtrl.text.trim(),
        'address': addrCtrl.text.trim(),
      });
      _loadCustomers();
    }
  }

  Future<void> _editCustomer(Customer c) async {
    final nameCtrl = TextEditingController(text: c.name);
    final phoneCtrl = TextEditingController(text: c.phone);
    final addrCtrl = TextEditingController(text: c.address);

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تعديل عميل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم')),
            TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'الهاتف')),
            TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'العنوان')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    );

    if (ok == true) {
      final db = await DbHelper.instance.database;
      await db.update(
        'customers',
        {
          'name': nameCtrl.text.trim(),
          'phone': phoneCtrl.text.trim(),
          'address': addrCtrl.text.trim(),
        },
        where: 'id = ?',
        whereArgs: [c.id],
      );
      _loadCustomers();
    }
  }

 Future<void> _deleteCustomer(int id) async {
  final db = await DbHelper.instance.database;

  final c = _customers.firstWhere((e) => e.id == id);

  // check sales
  final sales = await db.query(
    'sales',
    where: 'customer_name = ?',
    whereArgs: [c.name],
    limit: 1,
  );

  // check payments
  final payments = await db.query(
    'customer_payments',
    where: 'customer_name = ?',
    whereArgs: [c.name],
    limit: 1,
  );

  // لو فيه مبيعات أو مدفوعات → لا يمكن حذف العميل
  if (sales.isNotEmpty || payments.isNotEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          '⚠️ لا يمكن حذف العميل لوجود عمليات عليه',
          style: TextStyle(fontSize: 16),
        ),
        duration: Duration(seconds: 3),
      ),
    );
    return;
  }

  await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  _loadCustomers();
}

  Future<void> _showStatement(Customer c) async {
  final db = await DbHelper.instance.database;

  final creditSales = await db.rawQuery(
    'SELECT SUM(net_total) AS total FROM sales WHERE customer_name = ?',
    [c.name],
  );

  final payments = await db.rawQuery(
    'SELECT SUM(amount) AS total FROM customer_payments WHERE customer_name = ?',
    [c.name],
  );

  final credit = (creditSales.first['total'] as num?)?.toDouble() ?? 0;
  final paid   = (payments.first['total'] as num?)?.toDouble() ?? 0;
  final balance = credit - paid;

  showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('كشف حساب - ${c.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('إجمالي المشتريات: $credit'),
          Text('المدفوعات: $paid'),
          Text('الرصيد الحالي: $balance'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
      ],
    ),
  );
}

Future<void> _showPayments(Customer c) async {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('ميزة المدفوعات لم يتم تنفيذها بعد: ${c.name}')),
  );
}
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // زر الإضافة
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('إضافة عميل'),
                onPressed: _addCustomer,
              ),
            ],
          ),
        ),

        // البحث
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchCtrl,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'بحث باسم العميل أو رقم الهاتف',
            ),
            onChanged: (_) => _applyFilter(),
          ),
        ),

        const SizedBox(height: 12),

        // القائمة
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: _filteredCustomers.length,
                  itemBuilder: (_, i) {
                    final c = _filteredCustomers[i];
                    return ListTile(
                      title: Text(c.name),
                      subtitle: Text('${c.phone} - ${c.address}'),
                      onTap: () => _editCustomer(c),
                      trailing: Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    IconButton(
      tooltip: 'كشف حساب',
      icon: const Icon(Icons.receipt_long),
      onPressed: () => _showStatement(c),
    ),

    IconButton(
      tooltip: 'مدفوعات',
      icon: const Icon(Icons.payment),
      onPressed: () {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => CustomerPaymentsScreen(
        customerName: c.name,
      ),
    ),
  );
},

    ),

    IconButton(
      icon: const Icon(Icons.delete, color: Colors.red),
      onPressed: () => _deleteCustomer(c.id!),
    ),
  ],
),

                    );
                  },
                ),
        ),
      ],
    );
  }
}
