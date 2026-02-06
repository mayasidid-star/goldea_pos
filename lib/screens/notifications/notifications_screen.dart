import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/visits_repository.dart';
import '../../models/notification_model.dart';
import '../../models/visit.dart';
import '../../services/notification_service.dart';
import '../open_visit/open_visit_screen_v2.dart';

class NotificationsScreen extends StatefulWidget {
  final int userId;
  const NotificationsScreen({super.key, required this.userId});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<NotificationModel>> future;
  final NotificationService service = NotificationService();

  @override
  void initState() {
    super.initState();
    future = service.getForUser(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    final visitsRepo = context.read<VisitsRepository>();

    return Scaffold(
      appBar: AppBar(title: const Text("الإشعارات")),
      body: FutureBuilder<List<NotificationModel>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const Center(child: Text("لا توجد إشعارات"));
          }

          final list = snapshot.data!;

          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final n = list[i];

              return ListTile(
                title: Text(
                  n.title,
                  style: TextStyle(
                    fontWeight: n.isRead ? FontWeight.normal : FontWeight.bold,
                  ),
                ),
                subtitle: Text(n.body),
                trailing: n.isRead
                    ? null
                    : const Icon(Icons.circle, color: Colors.red, size: 10),
                onTap: () async {
                  // ✅ حفظ context محلياً
                  final currentContext = context;

                  if (n.visitId != null) {
                    try {
                      // ✅ إظهار مؤشر تحميل
                      showDialog(
                        context: currentContext,
                        barrierDismissible: false,
                        builder: (context) => const Center(
                          child: CircularProgressIndicator(),
                        ),
                      );

                      // ✅ وضع الإشعار كمقروء
                      await service.markRead(n.id);

                      // ✅ جلب جميع الزيارات
                      final allVisits = await visitsRepo.getVisits();

                      // ✅ البحث عن الزيارة
                      Visit? foundVisit;
                      for (var visit in allVisits) {
                        if (visit.id == n.visitId) {
                          foundVisit = visit;
                          break;
                        }
                      }

                      // ✅ إغلاق مؤشر التحميل
                      if (currentContext.mounted) {
                        Navigator.of(currentContext, rootNavigator: true).pop();
                      }

                      // ✅ فتح الزيارة بشكل صحيح
                      if (foundVisit != null && currentContext.mounted) {
                        Navigator.of(currentContext).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (_) => OpenVisitScreenV2(visit: foundVisit),
                          ),
                          (route) => route.isFirst,
                        );
                      } else if (currentContext.mounted) {
                        setState(() {
                          future = service.getForUser(widget.userId);
                        });

                        ScaffoldMessenger.of(currentContext).showSnackBar(
                          const SnackBar(
                            content: Text("⚠️ لم يتم العثور على الزيارة"),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      }
                    } catch (e) {
                      if (currentContext.mounted) {
                        Navigator.of(currentContext, rootNavigator: true).pop();
                        setState(() {
                          future = service.getForUser(widget.userId);
                        });

                        ScaffoldMessenger.of(currentContext).showSnackBar(
                          SnackBar(
                            content: Text("❌ خطأ: ${e.toString()}"),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    }
                  } else {
                    await service.markRead(n.id);
                    setState(() {
                      future = service.getForUser(widget.userId);
                    });

                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("هذا الإشعار غير مرتبط بزيارة"),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
