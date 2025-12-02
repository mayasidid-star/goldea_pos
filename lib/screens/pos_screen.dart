// ======================================================
//  POS SCREEN - GOLDEA POS (نسخة كاملة مع المخازن)
// ======================================================

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/db_helper.dart';
import '../models/product.dart';
import '../models/customer.dart';

import 'package:esc_pos_printer/esc_pos_printer.dart';
import 'package:esc_pos_utils/esc_pos_utils.dart';

import 'package:goldea_pos/screens/settings_screen.dart';

class PosItem {
  final Product product;
  double quantity;
  PosItem({required this.product, this.quantity = 1});
}

class PosScreen extends StatefulWidget {
  final int? currentUserId;

  const PosScreen({super.key, this.currentUserId});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  // ================================
  // CONTROLLERS & FOCUS
  // ================================
  final TextEditingController _barcodeCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _discountCtrl = TextEditingController(text: '0');
  final FocusNode _barcodeFocus = FocusNode();

  // ================================
  // DATA
  // ================================
  List<Map<String, dynamic>> _warehouses = [];
  int? _selectedWarehouseId;

  List<Product> _allProducts = [];
  List<Product> _filteredProducts = [];
  final List<PosItem> _cartItems = [];

  List<String> _categories = ['الكل'];
  String _selectedCategory = 'الكل';

  List<Customer> _customers = [];
  String? _selectedCustomer;

  String _paymentType = 'Cash';

  bool _loadingProducts = false;
  bool _savingInvoice = false;
  String? _message;
  int? _lastSaleId;

  // إعدادات الطابعة (شبكية)
  static const String _printerIp = '192.168.1.100'; // عدّلها لاحقاً من الإعدادات
  static const int _printerPort = 9100;

  // ================================
  // TOTALS
  // ================================
  double get _total =>
      _cartItems.fold(0, (sum, i) => sum + i.product.price * i.quantity);

  double get _discount => double.tryParse(_discountCtrl.text.trim()) ?? 0;

  double get _netTotal => (_total - _discount).clamp(0, double.infinity);

  // ================================
  // LIFECYCLE
  // ================================
  @override
  void initState() {
    super.initState();
    _loadProducts();
    _loadCustomers();
    _loadWarehouses();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadCustomers();
  }

  @override
  void dispose() {
    _barcodeCtrl.dispose();
    _searchCtrl.dispose();
    _discountCtrl.dispose();
    _barcodeFocus.dispose();
    super.dispose();
  }

  // ================================
  // SETTINGS / WAREHOUSES
  // ================================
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

  Future<bool> _isAutoPrintOn() async {
    final db = await DbHelper.instance.database;
    final res = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['auto_print'],
      limit: 1,
    );
    if (res.isEmpty) return false;
    return res.first['value'] == 'on';
  }

  // ================================
  // LOAD DATA
  // ================================
  Future<void> _loadProducts() async {
    setState(() {
      _loadingProducts = true;
    });

    final db = await DbHelper.instance.database;
    final res = await db.query('products', orderBy: 'name ASC');
    final prods = res.map((e) => Product.fromMap(e)).toList();

    final cats = <String>{};
    for (final p in prods) {
      if ((p.category ?? '').trim().isNotEmpty) {
        cats.add(p.category!.trim());
      }
    }

    setState(() {
      _allProducts = prods;
      _filteredProducts = prods;
      _categories = ['الكل', ...cats.toList()];
      _selectedCategory = 'الكل';
      _loadingProducts = false;
    });
  }

  Future<void> _loadCustomers() async {
    final db = await DbHelper.instance.database;
    final res = await db.query('customers', orderBy: 'name ASC');

    setState(() {
      _customers = res.map((e) => Customer.fromMap(e)).toList();
    });
  }

  // ================================
  // FILTER & SEARCH
  // ================================
  void _applyFilters() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final cat = _selectedCategory;

    setState(() {
      _filteredProducts = _allProducts.where((p) {
        final matchesSearch = q.isEmpty ||
            p.name.toLowerCase().contains(q) ||
            (p.barcode ?? '').toLowerCase().contains(q);

        final matchesCategory =
            (cat == 'الكل') || ((p.category ?? '').trim() == cat);

        return matchesSearch && matchesCategory;
      }).toList();
    });
  }

  // ================================
  // BARCODE LOGIC
  // ================================
  Future<Product?> _findProductByBarcode(String barcode) async {
    try {
      final local = _allProducts.firstWhere(
        (p) => (p.barcode ?? '') == barcode,
      );
      return local;
    } catch (_) {}

    final db = await DbHelper.instance.database;
    final res = await db.query(
      'products',
      where: 'barcode = ?',
      whereArgs: [barcode],
      limit: 1,
    );
    if (res.isEmpty) return null;
    return Product.fromMap(res.first);
  }

  Future<void> _addByBarcode() async {
    final code = _barcodeCtrl.text.trim();
    if (code.isEmpty) {
      _barcodeFocus.requestFocus();
      return;
    }

    final existingIndex =
        _cartItems.indexWhere((i) => i.product.barcode == code);
    if (existingIndex != -1) {
      setState(() {
        _cartItems[existingIndex].quantity += 1;
        _barcodeCtrl.clear();
        _message = null;
      });
      _barcodeFocus.requestFocus();
      return;
    }

    final product = await _findProductByBarcode(code);
    if (product == null) {
      setState(() {
        _message = 'لم يتم العثور على منتج بهذا الباركود';
      });
      _barcodeCtrl.clear();
      _barcodeFocus.requestFocus();
      return;
    }

    setState(() {
      _cartItems.add(PosItem(product: product, quantity: 1));
      _barcodeCtrl.clear();
      _message = null;
    });
    _barcodeFocus.requestFocus();
  }

  // ================================
  // CART
  // ================================
  void _addProductToCart(Product product) {
    final index = _cartItems.indexWhere((i) => i.product.id == product.id);
    setState(() {
      if (index != -1) {
        _cartItems[index].quantity += 1;
      } else {
        _cartItems.add(PosItem(product: product, quantity: 1));
      }
      _message = null;
    });
  }

  void _editQuantity(PosItem item) async {
    final ctrl = TextEditingController(text: item.quantity.toString());
    final res = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تعديل الكمية'),
        content: TextField(
          controller: ctrl,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'الكمية'),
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

    if (res == true) {
      final q = double.tryParse(ctrl.text.trim());
      if (q != null && q > 0) {
        setState(() {
          item.quantity = q;
        });
      }
    }
  }

  // ================================
  // CUSTOMER SELECTOR
  // ================================
  Widget _buildCustomerSelector() {
    return Autocomplete<Customer>(
      displayStringForOption: (c) => c.name,
      optionsBuilder: (TextEditingValue value) {
        if (value.text == '') return _customers;
        return _customers.where(
          (c) => c.name.toLowerCase().contains(value.text.toLowerCase()),
        );
      },
      onSelected: (Customer c) {
        setState(() => _selectedCustomer = c.name);
      },
      fieldViewBuilder: (context, ctrl, focus, _) {
        return TextField(
          controller: ctrl,
          focusNode: focus,
          decoration: const InputDecoration(
            labelText: 'بحث عن العميل',
            prefixIcon: Icon(Icons.person),
          ),
          onSubmitted: (_) {
            if (ctrl.text.isNotEmpty) {
              setState(() => _selectedCustomer = ctrl.text.trim());
            }
          },
        );
      },
    );
  }

  Future<void> _addCustomerFromPOS() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final addrController = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إضافة عميل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(labelText: 'الهاتف'),
            ),
            TextField(
              controller: addrController,
              decoration: const InputDecoration(labelText: 'العنوان'),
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

    if (ok == true) {
      final db = await DbHelper.instance.database;
      await db.insert('customers', {
        'name': nameController.text.trim(),
        'phone': phoneController.text.trim(),
        'address': addrController.text.trim(),
      });

      await _loadCustomers();

      setState(() {
        _selectedCustomer = nameController.text.trim();
      });
    }
  }

  Future<void> _chooseCustomer() async {
    final name = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SizedBox(
        height: 400,
        child: Column(
          children: [
            const SizedBox(height: 12),
            const Text(
              'اختر العميل',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                children: _customers.map((c) {
                  return ListTile(
                    title: Text(c.name),
                    leading: const Icon(Icons.person),
                    onTap: () => Navigator.pop(context, c.name),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );

    if (name != null) {
      setState(() => _selectedCustomer = name);
    }
  }

  // ================================
  // SAVE INVOICE
  // ================================
  Future<void> _saveInvoice() async {
    if (_cartItems.isEmpty) {
      setState(() {
        _message = 'لا توجد أصناف في السلة';
      });
      return;
    }

    if (_selectedWarehouseId == null) {
      setState(() {
        _message = 'يجب اختيار المخزن أولاً قبل حفظ الفاتورة';
      });
      return;
    }

    // تقييد البيع الآجل
    if (_paymentType == 'Credit') {
      if (_selectedCustomer == null || _selectedCustomer!.trim().isEmpty) {
        setState(() {
          _message = 'يجب اختيار عميل عند البيع الآجل (آجل)';
        });
        return;
      }
    }

    setState(() {
      _savingInvoice = true;
      _message = null;
    });

    try {
      final db = await DbHelper.instance.database;
      final now = DateTime.now();
      final dateStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(now);

      final saleId = await db.insert('sales', {
        'date': dateStr,
        'total': _total,
        'discount': _discount,
        'net_total': _netTotal,
        'payment_type': _paymentType,
        'customer_name': _selectedCustomer,
        'user_id': widget.currentUserId,
      });

      for (final item in _cartItems) {
        await db.insert('sales_items', {
          'sale_id': saleId,
          'product_id': item.product.id,
          'quantity': item.quantity,
          'unit_price': item.product.price,
          'line_total': item.product.price * item.quantity,
        });

        // تحديث كمية المخزون للمخزن المحدد
        final stock = await db.query(
          'warehouse_stock',
          where: 'product_id = ? AND warehouse_id = ?',
          whereArgs: [item.product.id, _selectedWarehouseId],
        );

        if (stock.isNotEmpty) {
          final current = (stock.first['qty'] as num).toDouble();
          await db.update(
            'warehouse_stock',
            {'qty': current - item.quantity},
            where: 'id = ?',
            whereArgs: [stock.first['id']],
          );
        }

        // تحديث الكمية في جدول المنتجات (إجمالي النظام)
        await db.rawUpdate(
          'UPDATE products SET quantity = quantity - ? WHERE id = ?',
          [item.quantity, item.product.id],
        );
      }

      setState(() {
        _cartItems.clear();
        _discountCtrl.text = '0';
        _selectedCustomer = null;
        _lastSaleId = saleId;
        _message = 'تم حفظ الفاتورة بنجاح (رقم $saleId)';
      });

      await _loadProducts();

      if (await _isAutoPrintOn()) {
        await _printReceipt(saleId);
      }
    } catch (e) {
      setState(() {
        _message = 'حدث خطأ أثناء حفظ الفاتورة';
      });
    } finally {
      setState(() {
        _savingInvoice = false;
      });
    }
  }

  // ================================
  // PRINT RECEIPT
  // ================================
  Future<void> _printReceipt(int saleId) async {
    try {
      final profile = await CapabilityProfile.load();
      final printer = NetworkPrinter(PaperSize.mm80, profile);
      final res = await printer.connect(_printerIp, port: _printerPort);

      if (res != PosPrintResult.success) {
        setState(() {
          _message = 'تم حفظ الفاتورة ولكن تعذر الاتصال بالطابعة';
        });
        return;
      }

      final db = await DbHelper.instance.database;

      final saleRes = await db.query(
        'sales',
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRes.isEmpty) {
        printer.disconnect();
        return;
      }
      final sale = saleRes.first;

      final itemsRes = await db.rawQuery('''
        SELECT s.quantity, s.unit_price, s.line_total, p.name
        FROM sales_items s
        JOIN products p ON p.id = s.product_id
        WHERE s.sale_id = ?
      ''', [saleId]);

      // عنوان البرنامج
      printer.text(
        'GOLDEA POS',
        styles: PosStyles(
          align: PosAlign.center,
          height: PosTextSize.size2,
          width: PosTextSize.size2,
        ),
        linesAfter: 1,
      );

      printer.text(
        'فاتورة مبيعات',
        styles: PosStyles(
          align: PosAlign.center,
          bold: true,
        ),
      );

      printer.hr();
      printer.text('رقم الفاتورة: $saleId');
      printer.text('التاريخ: ${sale['date']}');
      if (sale['customer_name'] != null) {
        printer.text('العميل: ${sale['customer_name']}');
      }
      printer.text('نوع الدفع: ${sale['payment_type']}');
      printer.hr();

      // رأس الجدول
      printer.row([
        PosColumn(text: 'الصنف', width: 6),
        PosColumn(
          text: 'الكمية',
          width: 2,
          styles: PosStyles(align: PosAlign.center),
        ),
        PosColumn(
          text: 'السعر',
          width: 2,
          styles: PosStyles(align: PosAlign.center),
        ),
        PosColumn(
          text: 'الإجمالي',
          width: 2,
          styles: PosStyles(align: PosAlign.center),
        ),
      ]);

      // تفاصيل الأصناف
      for (final it in itemsRes) {
        printer.row([
          PosColumn(
            text: '${it['name']}',
            width: 6,
          ),
          PosColumn(
            text: '${it['quantity']}',
            width: 2,
            styles: PosStyles(align: PosAlign.center),
          ),
          PosColumn(
            text: '${it['unit_price']}',
            width: 2,
            styles: PosStyles(align: PosAlign.center),
          ),
          PosColumn(
            text: '${it['line_total']}',
            width: 2,
            styles: PosStyles(align: PosAlign.center),
          ),
        ]);
      }

      printer.hr();
      printer.text('الإجمالي: ${sale['total']}');
      printer.text('الخصم: ${sale['discount']}');
      printer.text(
        'الصافي: ${sale['net_total']}',
        styles: PosStyles(bold: true),
      );
      printer.hr();

      printer.text(
        'شكراً لتعاملكم معنا',
        styles: PosStyles(align: PosAlign.center),
      );

      printer.feed(2);
      printer.cut();
      printer.disconnect();
    } catch (e) {
      setState(() {
        _message =
            'تم حفظ الفاتورة، لكن فشل في الطباعة (تحقق من الإعدادات)';
      });
    }
  }

  // ================================
  // UI HELPERS
  // ================================
  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: _barcodeCtrl,
                focusNode: _barcodeFocus,
                decoration: const InputDecoration(
                  labelText: 'باركود',
                  prefixIcon: Icon(Icons.qr_code_scanner),
                ),
                onSubmitted: (_) => _addByBarcode(),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _addByBarcode,
              icon: const Icon(Icons.add),
              label: const Text('إضافة بالباركود'),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 450,
              child: TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'بحث باسم المنتج أو الباركود',
                ),
                onChanged: (_) => _applyFilters(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecondBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: TextField(
              controller: _discountCtrl,
              decoration: const InputDecoration(labelText: 'خصم الفاتورة'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 12),
          DropdownButton<String>(
            value: _paymentType,
            items: const [
              DropdownMenuItem(value: 'Cash', child: Text('نقداً')),
              DropdownMenuItem(value: 'Card', child: Text('بطاقة')),
              DropdownMenuItem(value: 'Credit', child: Text('آجل')),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _paymentType = v);
            },
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 250,
            child: _buildCustomerSelector(),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: _addCustomerFromPOS,
            icon: const Icon(Icons.person_add),
            tooltip: 'إضافة عميل جديد',
          ),
          const SizedBox(width: 12),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _savingInvoice ? null : _saveInvoice,
              icon: _savingInvoice
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.check),
              label: const Text('حفظ الفاتورة'),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: (_lastSaleId == null || _savingInvoice)
                  ? null
                  : () async {
                      await _printReceipt(_lastSaleId!);
                    },
              icon: const Icon(Icons.print),
              label: const Text('طباعة'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsPanel() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _categories.map((cat) {
                final selected = cat == _selectedCategory;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _selectedCategory = cat;
                      });
                      _applyFilters();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loadingProducts
                ? const Center(child: CircularProgressIndicator())
                : _filteredProducts.isEmpty
                    ? const Center(
                        child: Text('لا توجد منتجات مطابقة للبحث'),
                      )
                    : GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          childAspectRatio: 3.2,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: _filteredProducts.length,
                        itemBuilder: (_, i) {
                          final p = _filteredProducts[i];
                          return InkWell(
                            onTap: () => _addProductToCart(p),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      p.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          p.price.toStringAsFixed(0),
                                          style: const TextStyle(
                                            fontSize: 14,
                                          ),
                                        ),
                                        Text(
                                          'مخزون: ${p.quantity.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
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

  Widget _buildCartAndTotals(TextStyle? totalStyle) {
    return Padding(
      padding: const EdgeInsets.only(right: 16, top: 16, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Card(
              child: _cartItems.isEmpty
                  ? const Center(
                      child: Text('لم يتم إضافة أي منتج إلى السلة بعد'),
                    )
                  : SingleChildScrollView(
                      child: DataTable(
                        columnSpacing: 8,
                        columns: const [
                          DataColumn(label: Text('المنتج')),
                          DataColumn(label: Text('الكمية')),
                          DataColumn(label: Text('السعر')),
                          DataColumn(label: Text('الإجمالي')),
                          DataColumn(label: Text('')),
                        ],
                        rows: _cartItems
                            .map(
                              (item) => DataRow(
                                cells: [
                                  DataCell(
                                    Text(item.product.name),
                                  ),
                                  DataCell(
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.remove,
                                            size: 16,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              if (item.quantity > 1) {
                                                item.quantity -= 1;
                                              }
                                            });
                                          },
                                        ),
                                        InkWell(
                                          onTap: () => _editQuantity(item),
                                          child: Text(
                                            item.quantity.toStringAsFixed(0),
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.add,
                                            size: 16,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              item.quantity += 1;
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      item.product.price.toStringAsFixed(0),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      (item.product.price * item.quantity)
                                          .toStringAsFixed(0),
                                    ),
                                  ),
                                  DataCell(
                                    IconButton(
                                      icon: const Icon(Icons.delete),
                                      onPressed: () {
                                        setState(() {
                                          _cartItems.remove(item);
                                        });
                                      },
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
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('إجمالي السلة:'),
                      Text(
                        _total.toStringAsFixed(0),
                        style: totalStyle,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('الخصم:'),
                      Text(
                        _discount.toStringAsFixed(0),
                      ),
                    ],
                  ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'الصافي:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        _netTotal.toStringAsFixed(0),
                        style: totalStyle?.copyWith(
                          fontSize: 20,
                          color: Colors.green.shade700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'ملاحظة: جهاز قارئ الباركود يكتب الكود في حقل الباركود ثم يرسل Enter تلقائياً.',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // ================================
  // BUILD
  // ================================
  @override
  Widget build(BuildContext context) {
    final totalStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.bold,
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('نقطة البيع POS'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'إعدادات POS / الطباعة',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildTopBar(),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _buildSecondBar(),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(
                _message!,
                style: TextStyle(
                  color: _message!.contains('خطأ')
                      ? Colors.red
                      : Colors.green,
                ),
              ),
            ),
          // اختيار المخزن
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 260,
                child: _warehouses.isEmpty
                    ? const Text(
                        'لم يتم تعريف مخازن بعد',
                        style: TextStyle(color: Colors.redAccent),
                      )
                    : DropdownButtonFormField<int>(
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
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _buildProductsPanel(),
                ),
                Expanded(
                  flex: 2,
                  child: _buildCartAndTotals(totalStyle),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
