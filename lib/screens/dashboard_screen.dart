import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/db_helper.dart';
import '../widgets/stat_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  double _todaySales = 0;
  int _todayInvoices = 0;
  double _todayExpenses = 0;
  double _todayProfit = 0;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final db = await DbHelper.instance.database;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final sales = await db.rawQuery(
      "SELECT SUM(net_total) as total, COUNT(*) as cnt FROM sales WHERE date LIKE ?",
      ['$today%'],
    );
    final expenses = await db.rawQuery(
      "SELECT SUM(amount) as total FROM expenses WHERE date LIKE ?",
      ['$today%'],
    );

    setState(() {
      _todaySales = (sales.first['total'] as num?)?.toDouble() ?? 0;
      _todayInvoices = (sales.first['cnt'] as int?) ?? 0;
      _todayExpenses = (expenses.first['total'] as num?)?.toDouble() ?? 0;
      _todayProfit = _todaySales - _todayExpenses;
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadStats,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              SizedBox(
                width: 260,
                child: StatCard(
                  title: 'مبيعات اليوم',
                  value: _todaySales.toStringAsFixed(0),
                  icon: Icons.point_of_sale,
                ),
              ),
              SizedBox(
                width: 260,
                child: StatCard(
                  title: 'عدد الفواتير',
                  value: _todayInvoices.toString(),
                  icon: Icons.receipt_long,
                ),
              ),
              SizedBox(
                width: 260,
                child: StatCard(
                  title: 'مصاريف اليوم',
                  value: _todayExpenses.toStringAsFixed(0),
                  icon: Icons.account_balance_wallet,
                ),
              ),
              SizedBox(
                width: 260,
                child: StatCard(
                  title: 'الربح التقريبي',
                  value: _todayProfit.toStringAsFixed(0),
                  icon: Icons.trending_up,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'مرحباً بك في Goldea POS',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'من هنا يمكنك متابعة مبيعات اليوم، المصاريف، والربح التقريبي. يمكنك التحديث بالسحب للأسفل.',
          ),
        ],
      ),
    );
  }
}
