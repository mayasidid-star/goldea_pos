
import 'package:flutter/material.dart';
import '../models/user.dart';
import '../widgets/side_menu.dart';
import '../core/db_helper.dart';
import 'dashboard_screen.dart';
import 'products_screen.dart';
import 'pos_screen.dart';
import 'sales_report_screen.dart';
import 'expenses_screen.dart';
import 'customers_screen.dart';
import 'settings_screen.dart';
import 'purchases_screen.dart';
import 'returns_screen.dart';
import 'suppliers_screen.dart';
import 'inventory_screen.dart';
import 'warehouses_screen.dart';





class MainLayout extends StatefulWidget {
  final AppUser currentUser;

  const MainLayout({super.key, required this.currentUser});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  int _selectedIndex = 0;
  bool _loadingStartup = true;

  @override
  void initState() {
    super.initState();
    _loadStartupScreen();
  }

  Future<void> _loadStartupScreen() async {
    try {
      final db = await DbHelper.instance.database;

      final res = await db.query(
        'settings',
        where: 'key = ?',
        whereArgs: ['startup_mode'],
        limit: 1,
      );

      int index = 0; // 0 = لوحة التحكم, 2 = POS

      if (res.isNotEmpty) {
        final value = res.first['value'] as String?;
        if (value == 'pos') {
          index = 2;
        } else {
          index = 0;
        }
      }

      if (!mounted) return;
      setState(() {
        _selectedIndex = index;
        _loadingStartup = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _selectedIndex = 0;
        _loadingStartup = false;
      });
    }
  }

  bool _canAccessIndex(int index) {
    final role = widget.currentUser.role.toLowerCase();

    // admin: كل شيء متاح
    if (role == 'admin') return true;

    // cashier: يسمح له بلوحة التحكم، POS، تقرير المبيعات فقط
    if (role == 'cashier') {
      // 0: dashboard, 2: POS, 3: sales report
      return index == 0 || index == 2 || index == 3;
    }

    // manager أو أي دور آخر: يمنع فقط الوصول إلى الإعدادات
    if (index == 6) {
      return false;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
  final screens = [
  const DashboardScreen(),                               // 0
  PosScreen(currentUserId: widget.currentUser.id),        // 1
  PosScreen(currentUserId: widget.currentUser.id),        // 2
  const ReturnsScreen(),                                  // 3
  const SalesReportScreen(),                              // 4
  PurchasesScreen(),                                      // 5
  const ReturnsScreen(),                                  // 6
  SuppliersScreen(),                                      // 7
  const ProductsScreen(),                                 // 8
  WarehousesScreen(),                                     // 9
  InventoryScreen(),                                      // 10
  const CustomersScreen(),                                // 11
  const ExpensesScreen(),                                 // 12
  const SettingsScreen(),                                 // 13
];



final titles = [
  'لوحة التحكم',
  'نقطة البيع',
  'فاتورة بيع',
  'المرتجعات',
  'تقرير المبيعات',
  'فاتورة شراء',
  'مردود مشتريات',
  'الموردين',
  'المنتجات',
  'المخازن',
  'الجرد',
  'العملاء',
  'المصاريف',
  'الإعدادات',
];


    if (_loadingStartup) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // تأكد أن selectedIndex ضمن النطاق
    if (_selectedIndex < 0 || _selectedIndex >= screens.length) {
      _selectedIndex = 0;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedIndex]),
      ),
      body: Row(
        children: [
          SideMenu(
            selectedIndex: _selectedIndex,
            onSelected: (i) {
              if (!_canAccessIndex(i)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('ليست لديك صلاحية لفتح هذه الشاشة'),
                  ),
                );
                return;
              }
              setState(() => _selectedIndex = i);
            },
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: screens[_selectedIndex],
          ),
        ],
      ),
    );
  }
}

