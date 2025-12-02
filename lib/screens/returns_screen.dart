import 'package:flutter/material.dart';
import '../core/db_helper.dart';

class ReturnsScreen extends StatefulWidget {
  const ReturnsScreen({super.key});

  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen> {
  List<Map<String, dynamic>> _sales = [];
  Map<String, dynamic>? _selectedSale;

  bool _loadingSales = false;
  bool _loadingItems = false;

  final List<_ReturnRow> _items = [];

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _loadSales() async {
    setState(() => _loadingSales = true);
    final db = await DbHelper.instance.database;

    final res = await db.query(
      'sales',
      orderBy: 'date DESC',
    );

    setState(() {
      _sales = res;
      _loadingSales = false;
    });
  }

  Future<void> _loadSaleItems() async {
    if (_selectedSale == null) return;

    setState(() {
      _loadingItems = true;
      _items.clear();
    });

    final saleId = _selectedSale!['id'] as int;
    final db = await DbHelper.instance.database;

    // أصناف الفاتورة
    final itemsRes = await db.rawQuery('''
      SELECT si.id, si.product_id, si.quantity, si.unit_price, p.name
      FROM sales_items si
      JOIN products p ON si.product_id = p.id
      WHERE si.sale_id = ?
    ''', [saleId]);

    for (final row in itemsRes) {
      final productId = row['product_id'] as int;
      final soldQty = (row['quantity'] as num).toDouble();
      final unitPrice = (row['unit_price'] as num).toDouble();

      // الكمية التي تم إرجاعها سابقاً من نفس الفاتورة وهذا الصنف
      final returnedRes = await db.rawQuery('''
        SELECT SUM(quantity) AS q
        FROM returns
        WHERE sale_id = ? AND product_id = ?
      ''', [saleId, productId]);

      final returnedQty =
          (returnedRes.first['q'] as num?)?.toDouble() ?? 0.0;

      double available = soldQty - returnedQty;
      if (available < 0) available = 0;

      if (available > 0) {
        _items.add(
          _ReturnRow(
            saleItemId: row['id'] as int,
            productId: productId,
            productName: row['name'] as String? ?? 'بدون اسم',
            soldQty: soldQty,
            availableQty: available,
            unitPrice: unitPrice,
          ),
        );
      }
    }

    setState(() => _loadingItems = false);
  }

  Future<void> _submitReturns() async {
    // هل يوجد أي كمية مرتجع؟
    final selected = _items.where((r) => r.returnQty > 0).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم تقم بإدخال أي كميات مرتجعة')),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تأكيد المرتجع'),
        content: const Text('هل أنت متأكد من تنفيذ المرتجع؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final db = await DbHelper.instance.database;
    final saleId = _selectedSale!['id'] as int;
    final customerName =
        _selectedSale!['customer_name'] as String? ?? 'بدون عميل';
    final now = DateTime.now().toIso8601String();

    for (final r in selected) {
      final refund = r.returnQty * r.unitPrice;

      // إضافة سجل في جدول المرتجعات
      await db.insert('returns', {
        'sale_id': saleId,
        'product_id': r.productId,
        'quantity': r.returnQty,
        'refund': refund,
        'date': now,
        'customer_name': customerName,
      });

      // إعادة الكمية إلى المخزون
      await db.rawUpdate(
        'UPDATE products SET quantity = quantity + ? WHERE id = ?',
        [r.returnQty, r.productId],
      );
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تنفيذ المرتجع بنجاح')),
    );

    // إعادة تحميل الأصناف لتحديث الكميات المتاحة
    _loadSaleItems();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مرتجع مبيعات')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // اختيار الفاتورة
            _buildSaleDropdown(),

            const SizedBox(height: 16),

            Expanded(
              child: _buildItemsArea(),
            ),

            const SizedBox(height: 8),

            // زر تنفيذ المرتجع
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed:
                    (_selectedSale == null || _loadingItems) ? null : _submitReturns,
                icon: const Icon(Icons.undo),
                label: const Text('تنفيذ المرتجع'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaleDropdown() {
    if (_loadingSales) {
      return const Center(child: CircularProgressIndicator());
    }

   return DropdownButtonFormField<int>(
  decoration: const InputDecoration(
    labelText: 'اختر فاتورة',
    border: OutlineInputBorder(),
  ),

  value: _selectedSale?['id'],
  isExpanded: true,

  items: _sales.map<DropdownMenuItem<int>>((s) {
    final id = s['id'] as int;
    final c = s['customer_name'] ?? 'بدون عميل';
    final date = s['date'] ?? '';

    return DropdownMenuItem<int>(
      value: id,
      child: Text('فاتورة #$id – $c – $date'),
    );
  }).toList(),

  onChanged: (val) {
    setState(() {
      _selectedSale = _sales.firstWhere((s) => s['id'] == val);
    });
    _loadSaleItems();
  },
);

  }

  Widget _buildItemsArea() {
    if (_selectedSale == null) {
      return const Center(
        child: Text(
          'اختر فاتورة أولاً لعرض الأصناف',
          style: TextStyle(fontSize: 18),
        ),
      );
    }

    if (_loadingItems) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_items.isEmpty) {
      return const Center(
        child: Text(
          'لا يوجد أصناف متاحة للمرتجع لهذه الفاتورة\n(ربما تم إرجاعها بالكامل سابقاً)',
          textAlign: TextAlign.center,
        ),
      );
    }

    return ListView.builder(
      itemCount: _items.length,
      itemBuilder: (_, i) {
        final r = _items[i];

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // دائرة جميلة فيها أول حرف من اسم الصنف
                CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.green.shade50,
                  child: Text(
                    r.productName.isNotEmpty
                        ? r.productName.characters.first
                        : '?',
                    style: TextStyle(
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.productName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('الكمية المباعة: ${r.soldQty}'),
                      Text('المتاح للمرتجع: ${r.availableQty}'),
                      Text('سعر الوحدة: ${r.unitPrice}'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'كمية المرتجع',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (val) {
                                final v = double.tryParse(val) ?? 0;
                                setState(() {
                                  r.returnQty = v.clamp(0, r.availableQty);
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                r.returnQty = r.availableQty;
                              });
                            },
                            child: const Text('إرجاع الكل'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// صف واحد لعنصر يمكن إرجاعه
class _ReturnRow {
  final int saleItemId;
  final int productId;
  final String productName;
  final double soldQty;
  final double availableQty;
  final double unitPrice;
  double returnQty;

  _ReturnRow({
    required this.saleItemId,
    required this.productId,
    required this.productName,
    required this.soldQty,
    required this.availableQty,
    required this.unitPrice,
    this.returnQty = 0,
  });
}
