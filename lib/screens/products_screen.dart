import 'package:flutter/material.dart';
import '../core/db_helper.dart';
import '../models/product.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  List<Product> _products = [];
  bool _loading = false;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    setState(() => _loading = true);
    final db = await DbHelper.instance.database;
    final res = await db.query(
      'products',
      where: _search.isNotEmpty ? 'name LIKE ? OR barcode LIKE ?' : null,
      whereArgs:
          _search.isNotEmpty ? ['%$_search%', '%$_search%'] : null,
      orderBy: 'name ASC',
    );
    setState(() {
      _products = res.map((e) => Product.fromMap(e)).toList();
      _loading = false;
    });
  }

  Future<void> _showProductDialog([Product? product]) async {
    final nameCtrl = TextEditingController(text: product?.name ?? '');
    final barcodeCtrl = TextEditingController(text: product?.barcode ?? '');
    final categoryCtrl = TextEditingController(text: product?.category ?? '');
    final priceCtrl =
        TextEditingController(text: product?.price.toString() ?? '');
    final costCtrl =
        TextEditingController(text: product?.costPrice?.toString() ?? '');
    final qtyCtrl =
        TextEditingController(text: product?.quantity.toString() ?? '0');
    final noteCtrl = TextEditingController(text: product?.note ?? '');

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(product == null ? 'إضافة منتج' : 'تعديل منتج'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم المنتج'),
                    validator: (v) =>
                        v == null || v.isEmpty ? 'مطلوب' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: barcodeCtrl,
                    decoration: const InputDecoration(labelText: 'الباركود'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: categoryCtrl,
                    decoration: const InputDecoration(labelText: 'الصنف'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: priceCtrl,
                    decoration: const InputDecoration(labelText: 'سعر البيع'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: costCtrl,
                    decoration:
                        const InputDecoration(labelText: 'سعر الشراء (اختياري)'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: qtyCtrl,
                    decoration: const InputDecoration(labelText: 'الكمية'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (result == true) {
      final db = await DbHelper.instance.database;
      final data = {
        'name': nameCtrl.text.trim(),
        'barcode': barcodeCtrl.text.trim(),
        'category': categoryCtrl.text.trim(),
        'price': double.tryParse(priceCtrl.text.trim()) ?? 0,
        'cost_price': double.tryParse(costCtrl.text.trim()),
        'quantity': double.tryParse(qtyCtrl.text.trim()) ?? 0,
        'note': noteCtrl.text.trim(),
      };

      if (product == null) {
        await db.insert('products', data);
      } else {
        await db.update('products', data,
            where: 'id = ?', whereArgs: [product.id]);
      }

      await _loadProducts();
    }
  }

  Future<void> _deleteProduct(Product product) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف منتج'),
        content: Text('هل أنت متأكد من حذف "${product.name}"؟'),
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

    if (confirm == true) {
      final db = await DbHelper.instance.database;
      await db.delete('products', where: 'id = ?', whereArgs: [product.id]);
      await _loadProducts();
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
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'بحث باسم المنتج أو الباركود',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) {
                    _search = v.trim();
                    _loadProducts();
                  },
                ),
              ),
              const SizedBox(width: 16),
              FilledButton.icon(
                onPressed: () => _showProductDialog(),
                icon: const Icon(Icons.add),
                label: const Text('إضافة منتج'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _loadProducts,
                  child: SingleChildScrollView(
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('الاسم')),
                        DataColumn(label: Text('الباركود')),
                        DataColumn(label: Text('الصنف')),
                        DataColumn(label: Text('السعر')),
                        DataColumn(label: Text('الكمية')),
                        DataColumn(label: Text('إجراءات')),
                      ],
                      rows: _products
                          .map(
                            (p) => DataRow(
                              cells: [
                                DataCell(Text(p.name)),
                                DataCell(Text(p.barcode ?? '')),
                                DataCell(Text(p.category ?? '')),
                                DataCell(Text(p.price.toStringAsFixed(0))),
                                DataCell(Text(p.quantity.toStringAsFixed(0))),
                                DataCell(
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit),
                                        onPressed: () =>
                                            _showProductDialog(p),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete),
                                        onPressed: () =>
                                            _deleteProduct(p),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
