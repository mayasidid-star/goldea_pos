import 'package:flutter/material.dart';
import '../core/db_helper.dart';
import '../models/product.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<Product> _items = [];
  List<Product> _filtered = [];
  bool _loading = false;

  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadInventory();
  }

  Future<void> _loadInventory() async {
    setState(() => _loading = true);

    final db = await DbHelper.instance.database;
    final res = await db.query('products', orderBy: 'name ASC');

    setState(() {
      _items = res.map((e) => Product.fromMap(e)).toList();
      _filtered = List.from(_items);
      _loading = false;
    });
  }

  void _search() {
    final text = _searchCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _filtered = List.from(_items));
    } else {
      setState(() {
        _filtered = _items.where((p) =>
          p.name.contains(text) ||
          (p.barcode ?? '').contains(text)
        ).toList();
      });
    }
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
                "جرد المخزون",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => _search(),
                  decoration: const InputDecoration(
                    hintText: "بحث عن منتج...",
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              FilledButton(
                onPressed: _loadInventory,
                child: const Text("تحديث"),
              ),
            ],
          ),
        ),

        Expanded(
          child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
            itemCount: _filtered.length,
            itemBuilder: (_, i) {
              final p = _filtered[i];
              return Card(
                child: ListTile(
                  title: Text(p.name),
                  subtitle: Text("الصنف: ${p.category ?? '-'}"),
                  trailing: Text(
                    "المخزون: ${p.quantity}",
                    style: TextStyle(
                      color: p.quantity > 0 ? Colors.green : Colors.red,
                      fontSize: 18,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
