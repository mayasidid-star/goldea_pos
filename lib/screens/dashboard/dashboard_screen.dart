import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/api/visits_api.dart';
import '../../data/repositories/patients_repository.dart';
import '../../data/repositories/visits_repository.dart';
import '../../models/notification_model.dart';
import '../../models/patient.dart';
import '../../models/user.dart';
import '../../models/visit.dart';
import '../../services/notification_service.dart';
import '../../theme/theme.dart';
import '../billing/billing_screen.dart';
import '../expenses/expenses_list_screen.dart';
import '../notifications/notifications_screen.dart';
import '../open_visit/open_visit_screen.dart';
import '../open_visit/open_visit_screen_v2.dart';
import '../patients/patients_screen.dart';

enum VisitsFilter { today, all }

class DashboardScreen extends StatefulWidget {
  final AppUser user;
  const DashboardScreen({super.key, required this.user});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool loading = true;

  VisitsFilter _filter = VisitsFilter.today;
  final TextEditingController _searchCtrl = TextEditingController();
  final GlobalKey _notificationsKey = GlobalKey();

  List<Visit> _allVisits = [];
  List<Visit> _filteredVisits = [];
  List<Patient> _patients = [];

  // 🔔 إشعارات
  List<NotificationModel> notifications = [];
  int unreadCount = 0;

  bool whatsappEnabled = false;
  bool viberEnabled = false;
  bool notificationsEnabled = true;

  String whatsappNumber = '';
  String viberNumber = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_applyFilter);
    _load();
    _loadSettings();
    _loadNotifications();
  }

  // ================= Notifications =================
  Future<void> _loadNotifications() async {
    if (!notificationsEnabled) return;

    final service = NotificationService();
    final list = await service.getForUser(widget.user.id); // userId

    setState(() {
      notifications = list;
      unreadCount = list.where((n) => !n.isRead).length;
    });
  }

  void _showNotificationsMenu() {
    final RenderBox buttonBox =
        _notificationsKey.currentContext?.findRenderObject() as RenderBox;
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    final Offset buttonTopLeft =
        buttonBox.localToGlobal(Offset.zero, ancestor: overlay);
    final Offset buttonBottomRight = buttonBox
        .localToGlobal(buttonBox.size.bottomRight(Offset.zero), ancestor: overlay);

    final RelativeRect position = RelativeRect.fromLTRB(
      buttonTopLeft.dx,
      buttonBottomRight.dy,
      overlay.size.width - buttonBottomRight.dx,
      overlay.size.height - buttonBottomRight.dy,
    );

    List<PopupMenuEntry<dynamic>> menuItems = [];

    // ✅ عنوان القائمة مع عدد الإشعارات غير المقروءة
    menuItems.add(
      PopupMenuItem(
        height: 36,
        enabled: false,
        child: Row(
          children: [
            const Icon(Icons.notifications, size: 16),
            const SizedBox(width: 8),
            const Text(
              "الإشعارات",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (unreadCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  unreadCount.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    menuItems.add(const PopupMenuDivider());

    // ✅ قائمة الإشعارات
    if (notifications.isNotEmpty) {
      final displayCount = notifications.length > 5 ? 5 : notifications.length;

      for (int i = 0; i < displayCount; i++) {
        final n = notifications[i];
        menuItems.add(
          PopupMenuItem(
            height: 48,
            child: ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: n.isRead ? Colors.grey : Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
              title: Text(
                n.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: n.isRead ? FontWeight.normal : FontWeight.w600,
                  color: n.isRead ? Colors.grey[700] : Colors.black,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                n.body,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey[600],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: n.visitId != null
                  ? const Icon(Icons.arrow_forward_ios,
                      size: 12, color: Colors.grey)
                  : null,
            ),
            onTap: () async {
              Navigator.pop(context);
              final service = NotificationService();
              await service.markRead(n.id);
              _loadNotifications();

              if (n.visitId != null) {
                await _openNotificationVisit(n.visitId!);
              }
            },
          ),
        );
      }
    } else {
      menuItems.add(
        PopupMenuItem(
          height: 40,
          enabled: false,
          child: Center(
            child: Text(
              "لا توجد إشعارات جديدة",
              style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
            ),
          ),
        ),
      );
    }

    // ✅ إذا كان هناك أكثر من 5 إشعارات، عرض زر "المزيد"
    if (notifications.length > 5) {
      final remainingCount = notifications.length - 5;
      menuItems.add(
        PopupMenuItem(
          height: 36,
          child: Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.more_horiz, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  "و $remainingCount أكثر",
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => NotificationsScreen(userId: widget.user.id),
              ),
            );
          },
        ),
      );
    }

    menuItems.add(const PopupMenuDivider());

    // ✅ زر "عرض الكل" في الأسفل
    menuItems.add(
      PopupMenuItem(
        height: 40,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.list, size: 18, color: Colors.blue),
            SizedBox(width: 8),
            Text(
              "عرض جميع الإشعارات",
              style: TextStyle(color: Colors.blue, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        onTap: () {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NotificationsScreen(userId: widget.user.id),
            ),
          );
        },
      ),
    );

    showMenu(
      context: context,
      position: position,
      items: menuItems,
    );
  }

  // ================= Settings =================
  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      whatsappEnabled = prefs.getBool('whatsapp_enabled') ?? false;
      viberEnabled = prefs.getBool('viber_enabled') ?? false;
      notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
      whatsappNumber = prefs.getString('whatsapp_number') ?? '';
      viberNumber = prefs.getString('viber_number') ?? '';
    });
  }

  // ================= Data =================
  Future<void> _load() async {
    setState(() => loading = true);
    final visitsRepo = context.read<VisitsRepository>();
    final patientsRepo = context.read<PatientsRepository>();

    _allVisits = await visitsRepo.getVisits();
    _patients = await patientsRepo.getPatients();

    _applyFilter();
    setState(() => loading = false);
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _applyFilter() {
    final now = DateTime.now();
    final q = _searchCtrl.text.trim().toLowerCase();

    List<Visit> list = List.of(_allVisits);

    if (_filter == VisitsFilter.today) {
      list = list.where((v) => _sameDay(v.visitDate, now)).toList();
    }

    if (q.isNotEmpty) {
      list = list.where((v) {
        return (v.patientName ?? '').toLowerCase().contains(q);
      }).toList();
    }

    list.sort((a, b) => a.visitDate.compareTo(b.visitDate));
    setState(() => _filteredVisits = list);
  }

  // ================= Navigation =================
  void _goPatients() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PatientsScreen(user: widget.user)),
    );
  }

  void _goBilling() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BillingScreen(user: widget.user)),
    );
  }

  void _goExpenses() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ExpensesListScreen()),
    );
  }

  Future<void> _newVisit() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const OpenVisitScreen()),
    );
    _load();
  }

  // ================= Communication =================
  Future<void> _openWhatsApp() async {
    if (whatsappNumber.isEmpty) return;
    final uri = Uri.parse("https://wa.me/$whatsappNumber");
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openViber() async {
    if (viberNumber.isEmpty) return;
    final uri = Uri.parse("viber://chat?number=$viberNumber");
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B0D10), Color(0xFF10141A), Color(0xFF0B0D10)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            _header(),
            const SizedBox(height: 16),
            _topActions(),
            const SizedBox(height: 16),
            Expanded(child: _todayVisits()),
          ],
        ),
      ),
    );
  }

  // ================= Header =================
  Widget _header() {
    return Row(
      children: [
        const Text(
          'Secretary Dashboard',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
        ),
        const Spacer(),
        if (notificationsEnabled)
          Stack(
            children: [
              IconButton(
                key: _notificationsKey,
                icon: const Icon(Icons.notifications),
                onPressed: _showNotificationsMenu,
              ),
              if (unreadCount > 0)
                Positioned(
                  right: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    child: Text(
                      unreadCount.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        if (whatsappEnabled) ...[
          const SizedBox(width: 8),
          _iconBtn(Icons.chat, _openWhatsApp),
        ],
        if (viberEnabled) ...[
          const SizedBox(width: 8),
          _iconBtn(Icons.chat_bubble, _openViber),
        ],
        const SizedBox(width: 8),
        _iconBtn(Icons.refresh, _load),
      ],
    );
  }

  // ================= Top Actions =================
  Widget _topActions() {
    return Row(
      children: [
        _actionBtn(Icons.add, 'New Visit', _newVisit),
        const SizedBox(width: 10),
        _actionBtn(Icons.person_add, 'New Patient', _goPatients),
        const SizedBox(width: 10),
        _actionBtn(Icons.people, 'Patients', _goPatients),
        const SizedBox(width: 10),
        _actionBtn(Icons.receipt_long, 'Billing', _goBilling),
        const SizedBox(width: 10),
        _actionBtn(Icons.payments_outlined, 'Expenses', _goExpenses),
      ],
    );
  }

  // ================= Visits =================
  Widget _todayVisits() {
    return _glass(
      child: Column(
        children: [
          Row(
            children: [
              const Text(
                'Today\'s Visits',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              const Spacer(),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _searchCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Search patient',
                    isDense: true,
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _filteredVisits.isEmpty
                ? const Center(child: Text('No visits today'))
                : ListView.builder(
                    itemCount: _filteredVisits.length,
                    itemBuilder: (_, i) {
                      final v = _filteredVisits[i];
                      return ListTile(
                        title: Text(v.patientName ?? ''),
                        subtitle: Text(v.visitDate.toString()),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ================= Helpers =================
  Widget _actionBtn(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.black.withOpacity(0.2),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: GoldeaColors.gold),
              const SizedBox(height: 6),
              Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Icon(icon, size: 18),
        ),
      ),
    );
  }

  Widget _glass({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withOpacity(0.10)),
          ),
          child: child,
        ),
      ),
    );
  }

  Future<void> _openVisitFromNotification(int visitId) async {
    try {
      // ✅ إظهار مؤشر تحميل
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // ✅ جلب بيانات الزيارة من السيرفر
      final visit = await VisitsApi.getById(visitId);

      // ✅ إغلاق مؤشر التحميل
      Navigator.pop(context);

      if (visit != null) {
        // ✅ فتح شاشة الزيارة
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OpenVisitScreenV2(visit: visit),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("❌ لم يتم العثور على الزيارة")),
        );

        // ✅ إذا لم نجد الزيارة، افتح شاشة الإشعارات كاملة
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NotificationsScreen(userId: widget.user.id),
          ),
        );
      }
    } catch (e) {
      // ✅ إغلاق مؤشر التحميل في حالة الخطأ
      if (context.mounted) Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("⚠️ خطأ في فتح الزيارة: ${e.toString()}")),
      );

      // ✅ في حالة الخطأ، افتح شاشة الإشعارات كاملة
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NotificationsScreen(userId: widget.user.id),
        ),
      );
    }
  }

  Future<void> _openNotificationVisit(int visitId) async {
    try {
      // ✅ الحصول على VisitsRepository
      final visitsRepo = context.read<VisitsRepository>();

      // ✅ إظهار مؤشر تحميل
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // ✅ جلب جميع الزيارات
      final allVisits = await visitsRepo.getVisits();

      // ✅ البحث عن الزيارة
      Visit? foundVisit;
      for (var visit in allVisits) {
        if (visit.id == visitId) {
          foundVisit = visit;
          break;
        }
      }

      // ✅ إغلاق مؤشر التحميل
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      if (foundVisit != null && context.mounted) {
        // ✅ استخدام pushAndRemoveUntil للتأكد من نظافة navigation stack
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => OpenVisitScreenV2(visit: foundVisit),
          ),
          (route) => route.settings.name == '/dashboard',
        );
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("لم يتم العثور على الزيارة (ID: $visitId)"),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("خطأ: ${e.toString()}"),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
}
