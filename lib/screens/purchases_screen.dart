import 'package:flutter/material.dart';
import '../core/db_helper.dart';

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {

  final _supplierCtrl = TextEditingController();
  final _invoiceCtrl = TextEditingController();
  final _paymentTypes = ['نقد', 'آجل'];
  String _paymentType = 'نقد';

  List<_PurchaseRow> _rows = [_PurchaseRow()];

  // المخازن
  List<Map<String, dynamic>> _warehouses = [];
  int? _selectedWarehouseId;

  @override
  void initState() {
    super.initState();
    _loadWarehouses();
  }

  Future<void> _loadWarehouses() async {
    final db = await DbHelper.instance.database;
    final data = await db.query('warehouses');

    setState(() {
      _warehouses = data;
      if (_warehouses.isNotEmpty) {
        _selectedWarehouseId = _warehouses.first['id'] as int;
      }
    });
  }

  double _calcTotal() {
    return _rows.fold(0, (sum, r) => sum + r.lineTotal);
  }

  Future<void> _clearForm() async {
    setState(() {
      _rows = [_PurchaseRow()];
      _supplierCtrl.clear();
      _invoiceCtrl.clear();
    });
  }

  Future<void> _save() async {
    if (_supplierCtrl.text.isEmpty) {
      _showMsg('أدخل اسم المورد');
      return;
    }

    if (_rows.every((r) => r.quantity == 0 || r.unitPrice == 0)) {
      _showMsg('لا توجد أصناف صالحة');
      return;
    }

    if (_selectedWarehouseId == null) {
      _showMsg('اختر المخزن');
      return;
    }

    final db = await DbHelper.instance.database;
    final total = _calcTotal();
    final now = DateTime.now().toIso8601String();

    final purchaseId = await db.insert('purchases', {
      'supplier_name': _supplierCtrl.text,
      'invoice_no': _invoiceCtrl.text,
      'date': now,
      'payment_type': _paymentType,
      'total': total,
    });

    for (final r in _rows) {
      if (r.productName.isEmpty || r.quantity <= 0) continue;

      final line = r.quantity * r.unitPrice;

      await db.insert('purchase_items', {
        'purchase_id': purchaseId,
        'product_id': r.productId,
        'quantity': r.quantity,
        'unit_price': r.unitPrice,
        'line_total': line,
      });

      // حركة المخزون
      await db.insert('inventory_movements', {
        'product_id': r.productId,
        'warehouse_id': _selectedWarehouseId,
        'qty': r.quantity,
        'type': 'purchase',
        'date': now,
      });

      // تحديث warehouse_stock
      final existingStock = await db.query(
        'warehouse_stock',
        where: 'product_id = ? AND warehouse_id = ?',
        whereArgs: [r.productId, _selectedWarehouseId],
      );

      if (existingStock.isEmpty) {
        await db.insert('warehouse_stock', {
          'product_id': r.productId,
          'warehouse_id': _selectedWarehouseId,
          'qty': r.quantity,
        });
      } else {
        final currentQty = (existingStock.first['qty'] as num).toDouble();
        final newQty = currentQty + r.quantity;
        await db.update(
          'warehouse_stock',
          {'qty': newQty},
          where: 'id = ?',
          whereArgs: [existingStock.first['id']],
        );
      }

      // تحديث إجمالي المنتج
      await db.rawUpdate(
        'UPDATE products SET quantity = quantity + ? WHERE id = ?',
        [r.quantity, r.productId],
      );
    }

    _showMsg('تم حفظ فاتورة الشراء');
    _clearForm();
  }

  void _showMsg(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فاتورة مشتريات')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _supplierCtrl,
              decoration: const InputDecoration(
                labelText: 'اسم المورد',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _invoiceCtrl,
              decoration: const InputDecoration(
                labelText: 'رقم الفاتورة',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),

            DropdownButtonFormField<int>(
              value: _selectedWarehouseId,
              items: _warehouses.map((w) {
                return DropdownMenuItem<int>(
                  value: w['id'] as int,
                  child: Text(w['name'] as String),
                );
              }).toList(),
              onChanged: (val) {
                setState(() => _selectedWarehouseId = val);
              },
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'المخزن',
              ),
            ),

            const SizedBox(height: 8),

            DropdownButtonFormField(
              value: _paymentType,
              items: _paymentTypes.map((t) =>
                  DropdownMenuItem(
                    value: t,
                    child: Text(t),
                  )
              ).toList(),
              onChanged: (val) {
                setState(() => _paymentType = val.toString());
              },
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'طريقة الدفع',
              ),
            ),

            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _rows.length,
                itemBuilder: (_, i) => _buildRow(i),
              ),
            ),
            Text(
              'الإجمالي: ${_calcTotal().toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _save,
                child: const Text('حفظ المشتريات'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(int i) {
    final r = _rows[i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'اسم المنتج',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => r.productName = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'كمية',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) =>
                      setState(() => r.quantity = double.tryParse(v) ?? 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'سعر الشراء',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) =>
                      setState(() => r.unitPrice = double.tryParse(v) ?? 0),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PurchaseRow {
  int productId = 0;
  String productName = '';
  double quantity = 0;
  double unitPrice = 0;

  double get lineTotal => quantity * unitPrice;
}
