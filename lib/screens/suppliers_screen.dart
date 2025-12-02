import 'package:flutter/material.dart';
import '../core/db_helper.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  List<Map<String, dynamic>> _suppliers = [];

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
  }

  Future<void> _loadSuppliers() async {
    final db = await DbHelper.instance.database;
    final res = await db.query('suppliers', orderBy: 'name ASC');
    setState(() => _suppliers = res);
  }

  Future<void> _addSupplier() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إضافة مورد جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(decoration: const InputDecoration(labelText: 'الاسم'), controller: _nameCtrl),
            TextField(decoration: const InputDecoration(labelText: 'الهاتف'), controller: _phoneCtrl),
            TextField(decoration: const InputDecoration(labelText: 'العنوان'), controller: _addressCtrl),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    );

    if (ok != true) return;

    final db = await DbHelper.instance.database;

    await db.insert('suppliers', {
      'name': _nameCtrl.text,
      'phone': _phoneCtrl.text,
      'address': _addressCtrl.text,
    });

    _nameCtrl.clear();
    _phoneCtrl.clear();
    _addressCtrl.clear();

    _loadSuppliers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الموردين')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addSupplier,
        child: const Icon(Icons.add),
      ),
      body: ListView.builder(
        itemCount: _suppliers.length,
        itemBuilder: (_, i) {
          final s = _suppliers[i];
          return ListTile(
            title: Text(s['name']),
            subtitle: Text('${s['phone']} — ${s['address']}'),
          );
        },
      ),
    );
  }
}
