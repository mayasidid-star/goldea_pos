import 'package:flutter/material.dart';
import '../core/db_helper.dart';

class WarehousesScreen extends StatefulWidget {
  const WarehousesScreen({super.key});

  @override
  State<WarehousesScreen> createState() => _WarehousesScreenState();
}

class _WarehousesScreenState extends State<WarehousesScreen> {
  List<Map<String, dynamic>> _items = [];
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await DbHelper.instance.database;
    final data = await db.query('warehouses');
    setState(() => _items = data);
  }

  Future<void> _add() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;

    final db = await DbHelper.instance.database;
    await db.insert('warehouses', {'name': name});

    _controller.clear();
    _load();
  }

  Future<void> _edit(int id, String oldName) async {
    _controller.text = oldName;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("تعديل اسم المخزن"),
        content: TextField(
          controller: _controller,
          decoration: const InputDecoration(labelText: "اسم المخزن"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("إلغاء"),
          ),
          TextButton(
            onPressed: () async {
              final db = await DbHelper.instance.database;
              await db.update(
                'warehouses',
                {'name': _controller.text.trim()},
                where: 'id = ?',
                whereArgs: [id],
              );
              Navigator.pop(context);
              _controller.clear();
              _load();
            },
            child: const Text("حفظ"),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(int id) async {
  final db = await DbHelper.instance.database;

  // تحقق من وجود حركة للمخزن في جدول التحركات
  final movements = await db.query(
    'inventory_movements',
    where: 'warehouse_id = ?',
    whereArgs: [id],
  );

  // تحقق من وجود رصيد للمخزن في جدول المخزون
  final stock = await db.query(
    'warehouse_stock',
    where: 'warehouse_id = ?',
    whereArgs: [id],
  );

  if (movements.isNotEmpty || stock.isNotEmpty) {
    showDialog(
      context: context,
      builder: (_) => const AlertDialog(
        title: Text("لا يمكن الحذف"),
        content: Text("لا يمكن حذف المخزن لوجود حركة أو رصيد مخزون مرتبط به."),
      ),
    );
    return;
  }

  // حذف آمن إذا لا توجد حركة
  await db.delete('warehouses', where: 'id = ?', whereArgs: [id]);
  _load();
}


  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Text(
                'إدارة المخازن',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              SizedBox(
                width: 250,
                child: TextField(
                  controller: _controller,
                  decoration: const InputDecoration(
                    labelText: 'اسم المخزن',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _add,
                child: const Text("إضافة"),
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView.builder(
            itemCount: _items.length,
            itemBuilder: (_, i) {
              final item = _items[i];
              return ListTile(
                title: Text(item['name']),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _edit(item['id'], item['name']),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete),
                      onPressed: () => _delete(item['id']),
                    ),
                  ],
                ),
              );
            },
          ),
        )
      ],
    );
  }
}
