import 'package:flutter/material.dart';

class SideMenu extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const SideMenu({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  State<SideMenu> createState() => _SideMenuState();
}

class _SideMenuState extends State<SideMenu> {
  bool openSales = false;
  bool openPurchases = false;
  bool openStock = false;

  final Color gold = const Color(0xFFFFC300);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      color: Colors.black,
      child: ListView(
        children: [
          const SizedBox(height: 20),

          _item(Icons.dashboard, "لوحة التحكم", 0),

          _item(Icons.point_of_sale, "نقطة البيع", 1),

          _expand(
            "المبيعات",
            Icons.shopping_cart,
            openSales,
            () => setState(() => openSales = !openSales),
            [
              _sub("فاتورة بيع", 2),
              _sub("المرتجعات", 3),
              _sub("تقرير المبيعات", 4),
            ],
          ),

          _expand(
            "المشتريات",
            Icons.shopping_bag,
            openPurchases,
            () => setState(() => openPurchases = !openPurchases),
            [
              _sub("فاتورة شراء", 5),
              _sub("مردود مشتريات", 6),
              _sub("الموردين", 7),
            ],
          ),

          _expand(
            "المخزون",
            Icons.inventory,
            openStock,
            () => setState(() => openStock = !openStock),
            [
              _sub("المنتجات", 8),
              _sub("المخازن", 9),
              _sub("الجرد", 10),
            ],
          ),

          _item(Icons.people, "العملاء", 11),
          _item(Icons.money, "المصاريف", 12),
          _item(Icons.settings, "الإعدادات", 13),
        ],
      ),
    );
  }

  Widget _item(IconData icon, String title, int index) {
    final selected = widget.selectedIndex == index;
    final color = selected ? gold : Colors.white;

    return ListTile(
      leading: Icon(icon, color: gold),
      title: Text(title, style: TextStyle(color: color, fontSize: 16)),
      tileColor: selected ? gold.withOpacity(.15) : null,
      onTap: () => widget.onSelected(index),
    );
  }

  Widget _expand(String title, IconData icon, bool open,
      VoidCallback onTap, List<Widget> children) {
    return Column(
      children: [
        ListTile(
          leading: Icon(icon, color: gold),
          title: Text(title,
              style: const TextStyle(color: Colors.white, fontSize: 16)),
          trailing: Icon(
            open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
            color: gold,
          ),
          onTap: onTap,
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(right: 40),
            child: Column(children: children),
          )
      ],
    );
  }

  Widget _sub(String t, int i) {
    final selected = widget.selectedIndex == i;
    return ListTile(
      title: Text(t,
          style: TextStyle(
            color: selected ? gold : Colors.white,
            fontSize: 15,
          )),
      onTap: () => widget.onSelected(i),
    );
  }
}
