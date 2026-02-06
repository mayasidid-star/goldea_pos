import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_routes.dart';
import '../billing/billing_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'tabs/tab_medications.dart';
// Repositories
import '../../data/repositories/visits_repository.dart';
import '../../data/repositories/patients_repository.dart';
import '../../data/repositories/files_repository.dart';
import '../../data/repositories/billing_repository.dart';
import '../../../data/repositories/visit_follow_up_repository.dart';
// APIs
import '../../data/api/visits_api.dart';
import '../../data/api/files_api.dart';
import '../../core/api/api_service.dart';
// Models
import '../../models/visit.dart';
import '../../models/patient.dart';
import '../../models/visit_vitals_model.dart';
import '../../models/file_attachment.dart';
import '../../models/billing.dart';
// Tabs
import 'tabs/tab_patient_visit.dart';
import 'tabs/tab_vitals.dart';
import 'tabs/tab_history_clean.dart';
import 'tabs/tab_assessment.dart';
import 'tabs/tab_follow_up.dart';
import 'tabs/tab_visit_summary.dart';
import 'tabs/tab_investigations.dart';
import 'tabs/pick_item_models.dart';

class OpenVisitScreenV2 extends StatefulWidget {
  final Visit? visit;
  final bool readOnly;
  final Patient? initialPatient;

  const OpenVisitScreenV2({
    super.key,
    this.visit,
    this.readOnly = false,
    this.initialPatient,
  });

  @override
  State<OpenVisitScreenV2> createState() => _OpenVisitScreenV2State();
}

class _OpenVisitScreenV2State extends State<OpenVisitScreenV2>
    with SingleTickerProviderStateMixin {
  bool _invoiceOpen = false;
  bool _openingInvoice = false;
  Visit? _currentVisit;
  int? _currentVisitId;
  List<PickItemWithNotes> visitItems = [];
  List<PickItemWithNotes> diagnosisItems = [];
  List<PickItemWithNotes> medicationsItems = [];
  List<PickItemWithNotes> investigationItems = [];
  Billing? _invoiceBilling;
  // باقي الكود...

  // ===== Data =====
  late Future<List<Patient>> _patientsFuture;
  List<Patient> _patientsCache = const [];
  Future<void> _reloadPatients() async {
    final repo = context.read<PatientsRepository>();
    final list = await repo.getPatients();

    setState(() {
      _patientsCache = list;
      _patientsFuture = Future.value(list);
    });
  }

  int? _invoiceVisitId;

  void _openInvoicePanel(int visitId) {
    setState(() {
      _invoiceVisitId = visitId;
      _invoiceOpen = true;
    });
  }

  void _closeInvoicePanel() {
    setState(() {
      _invoiceOpen = false;
    });
  }

  // ===== Form =====
  final _formKey = GlobalKey<FormState>();

  // ===== Patient selector =====
  final TextEditingController patientSearchCtrl = TextEditingController();
  int? patientId;
  Patient? selectedPatient;
  bool _routeArgsHandled = false;

  void _applyPatient(Patient p) {
    if (p.id == null) return;

    setState(() {
      selectedPatient = p;
      patientId = p.id;
      patientSearchCtrl.text =
          '${p.fullName} (${p.fileNumber ?? "-"} | ${p.phone ?? "-"})';
    });
  }

  // ===== Core Visit Info =====
  final complaintCtrl = TextEditingController();
  final reasonCtrl = TextEditingController();

  // ===== History =====
  final pmhCtrl = TextEditingController();
  final surgicalCtrl = TextEditingController();
  final familyCtrl = TextEditingController();
  final socialCtrl = TextEditingController();
  final clinicalExamCtrl = TextEditingController();
  final radiologyCtrl = TextEditingController();
  // ===== Assessment =====
  final diagnosisCtrl = TextEditingController();
  final medicationsCtrl = TextEditingController();

  // ===== Follow-up =====
  DateTime? followUp;
  bool isNewVisit = true;
  bool _effectiveReadOnly = false;
  // ===== Tabs =====
  late final TabController tabController;

  // =========================
  // VITALS
  // =========================
  final bpSysCtrl = TextEditingController();
  final bpDiaCtrl = TextEditingController();

  final hrCtrl = TextEditingController();
  final tempCtrl = TextEditingController();
  final rrCtrl = TextEditingController(); // UI only for now
  final spo2Ctrl = TextEditingController();

  final weightCtrl = TextEditingController();
  final heightCtrl = TextEditingController();

  // computed
  double? bmi;
  int? map;

  // API-loaded vitals row
  VisitVitals? loadedVitals;

  bool vitalsLoadedOnce = false;
  bool vitalsLoading = false;

  bool saving = false;

  // Pain
  double painScore = 0; // 0..10

  // =========================
  // Attachments (Files)
  // =========================
  late final FilesRepository _filesRepo;
  List<FileAttachment> _files = [];
  bool _filesLoading = false;
  bool _filesInited = false;

  // =========================
  // Previous Visits (Timeline)
  // =========================
  bool _timelineLoading = false;
  List<Visit> _previousVisits = [];

  @override
  void initState() {
    super.initState();
    saving = false;
    _currentVisit = widget.visit;
    _currentVisitId = widget.visit?.id;
    _effectiveReadOnly = false;
    // لو جاي عبر constructor مباشرة (New Visit)
    final p = widget.initialPatient;
    if (p != null) {
      selectedPatient = p;
      patientId = p.id;
      patientSearchCtrl.text =
          '${p.fullName} (${p.fileNumber ?? "-"} | ${p.phone ?? "-"})';
    }

    // لو تعديل زيارة
    if (widget.visit != null) {
      _loadVisit(widget.visit!);
      _currentVisit = widget.visit;

      // fallback سريع لاسم الزيارة لو موجود
      if (widget.visit?.patientName != null &&
          patientSearchCtrl.text.trim().isEmpty) {
        patientSearchCtrl.text = widget.visit!.patientName!;
      }
    }

    _patientsFuture = _loadPatients();

    tabController = TabController(length: 10, vsync: this);
    tabController.addListener(_onTabChanged);

    weightCtrl.addListener(_recalcComputed);
    heightCtrl.addListener(_recalcComputed);
    bpSysCtrl.addListener(_recalcComputed);
    bpDiaCtrl.addListener(_recalcComputed);

    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5070'));
    _filesRepo = FilesRepository(FilesApi(dio));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeArgsHandled) return;
    _routeArgsHandled = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      // ✅ readOnly override
      final ro = args['readOnly'];
      if (ro is bool) {
        _effectiveReadOnly = ro;
      }

      // ✅ patient override (إن وجد)
      final p = args['patient'];
      if (p is Patient) {
        _applyPatient(p);
      }
    }

    setState(() {});
  }

  @override
  void dispose() {
    tabController.removeListener(_onTabChanged);
    tabController.dispose();

    patientSearchCtrl.dispose();

    complaintCtrl.dispose();
    reasonCtrl.dispose();

    pmhCtrl.dispose();
    surgicalCtrl.dispose();
    familyCtrl.dispose();
    socialCtrl.dispose();

    diagnosisCtrl.dispose();
    medicationsCtrl.dispose();

    bpSysCtrl.dispose();
    bpDiaCtrl.dispose();
    hrCtrl.dispose();
    tempCtrl.dispose();
    rrCtrl.dispose();
    spo2Ctrl.dispose();
    weightCtrl.dispose();
    heightCtrl.dispose();

    super.dispose();
  }

  // =========================
  // LOAD VISIT (edit)
  // =========================
  void _loadVisit(Visit v) {
    complaintCtrl.text = v.complaint ?? '';
    reasonCtrl.text = v.reasonOfVisit ?? '';

    pmhCtrl.text = v.pmh ?? '';
    surgicalCtrl.text = v.surgicalHistory ?? '';
    familyCtrl.text = v.familyHistory ?? '';
    socialCtrl.text = v.socialHistory ?? '';

    diagnosisCtrl.text = v.diagnosis ?? '';
    medicationsCtrl.text = v.medications ?? '';

    followUp = v.followUpDate;
    isNewVisit = v.isNewVisit;

    patientId = v.patientId;

    _applyQuickVisitVitalsStringsToInputs(v);
  }

  void _applyQuickVisitVitalsStringsToInputs(Visit v) {
    final bpStr = (v.bp ?? '').trim();
    if (bpStr.contains('/')) {
      final parts = bpStr.split('/');
      if (bpSysCtrl.text.trim().isEmpty) bpSysCtrl.text = parts[0].trim();
      if (parts.length > 1 && bpDiaCtrl.text.trim().isEmpty) {
        bpDiaCtrl.text = parts[1].trim();
      }
    }
    if (hrCtrl.text.trim().isEmpty && (v.hr ?? '').trim().isNotEmpty) {
      hrCtrl.text = (v.hr ?? '').trim();
    }
    if (tempCtrl.text.trim().isEmpty && (v.temp ?? '').trim().isNotEmpty) {
      tempCtrl.text = (v.temp ?? '').trim();
    }
    if (weightCtrl.text.trim().isEmpty && (v.weight ?? '').trim().isNotEmpty) {
      weightCtrl.text = (v.weight ?? '').trim();
    }
    if (spo2Ctrl.text.trim().isEmpty && (v.spo2 ?? '').trim().isNotEmpty) {
      spo2Ctrl.text = (v.spo2 ?? '').trim();
    }
  }

  void _onPatientSelected(Patient p) {
    setState(() {
      selectedPatient = p;
      patientId = p.id;

      patientSearchCtrl.text =
          '${p.fullName} (${p.fileNumber ?? "-"} | ${p.phone ?? "-"})';
    });
  }

  Future<void> _loadVisitById(int id) async {
    final visit = await VisitsApi.getById(id);

    if (visit != null) {
      setState(() {
        _currentVisit = visit;
        _currentVisitId = visit.id;
      });
      _loadVisit(visit);
    }
  }

  // =========================
  // PATIENTS
  // =========================
  Future<List<Patient>> _loadPatients() async {
    final repo = context.read<PatientsRepository>();
    final patients = await repo.getPatients();
    _patientsCache = patients;

    // إذا عندك patientId لكن selectedPatient مو مضبوط، اربطها
    final pid = patientId ?? widget.visit?.patientId;
    if (pid != null) {
      final found = patients.where((x) => x.id == pid).toList();
      if (found.isNotEmpty) {
        final p = found.first;
        selectedPatient = p;
        patientId = p.id;

        // لا تكتب على النص إذا كان موجود (حتى ما نمسح initialPatient)
        if (patientSearchCtrl.text.trim().isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            patientSearchCtrl.text =
                '${p.fullName} (${p.fileNumber ?? "-"} | ${p.phone ?? "-"})';
            setState(() {});
          });
        }
      }
    }

    return patients;
  }

  // =========================
  // TAB LISTENER
  // =========================
  void _onTabChanged() {
    if (tabController.indexIsChanging) return;

    // Vitals = 1 ✅
    if (tabController.index == 1) {
      _ensureVitalsLoaded();
      _currentVisitId = _currentVisit?.id ?? widget.visit?.id;
      vitalsLoadedOnce = false;
    }

    // Attachments = 8 ✅ (مش 7)
    if (tabController.index == 8) {
      _ensureFilesLoaded();
    }

    // Previous Visits Timeline = 9 ✅ (مش 8)
    if (tabController.index == 9) {
      _loadPreviousVisitsTimeline();
    }
  }

  // =========================
  // COMPUTED
  // =========================
  void _recalcComputed() {
    final w = double.tryParse(weightCtrl.text.trim());
    final hCm = double.tryParse(heightCtrl.text.trim());

    if (w != null && hCm != null && hCm > 0) {
      final hM = hCm / 100.0;
      bmi = w / (hM * hM);
    } else {
      bmi = null;
    }

    final sys = int.tryParse(bpSysCtrl.text.trim());
    final dia = int.tryParse(bpDiaCtrl.text.trim());
    if (sys != null && dia != null) {
      map = (dia + ((sys - dia) / 3.0)).round();
    } else {
      map = null;
    }

    if (mounted) setState(() {});
  }

  // =========================
  // VITALS LOAD
  // =========================
  Future<void> _ensureVitalsLoaded() async {
    final visitId = _currentVisitId;
    if (visitId == null) return;
    if (vitalsLoading) return;

    setState(() {
      vitalsLoading = true;
    });

    try {
      final repo = context.read<VisitsRepository>();
      final vitals = await repo.getVisitVitals(visitId);

      if (vitals != null) {
        loadedVitals = vitals;

        bpSysCtrl.text = vitals.bpSys?.toString() ?? '';
        bpDiaCtrl.text = vitals.bpDia?.toString() ?? '';
        hrCtrl.text = vitals.heartRate?.toString() ?? '';
        tempCtrl.text = vitals.temperature?.toString() ?? '';
        rrCtrl.text = vitals.respiratoryRate?.toString() ?? '';
        weightCtrl.text = vitals.weight?.toString() ?? '';
        heightCtrl.text = vitals.height?.toString() ?? '';
        spo2Ctrl.text = vitals.spo2?.toString() ?? '';
        painScore = (vitals.painScore ?? 0).toDouble();

        _recalcComputed();
      }

      vitalsLoadedOnce = true;
    } finally {
      if (mounted) setState(() => vitalsLoading = false);
    }
  }

  // =========================
  // VITALS SAVE (unchanged behavior)
  // =========================
  Future<void> saveVitals({required int visitId}) async {
    final sys = int.tryParse(bpSysCtrl.text.trim());
    final dia = int.tryParse(bpDiaCtrl.text.trim());
    final hr = int.tryParse(hrCtrl.text.trim());
    final rr = int.tryParse(rrCtrl.text.trim()); // UI only now
    final temp = double.tryParse(tempCtrl.text.trim());
    final wt = double.tryParse(weightCtrl.text.trim());
    final ht = double.tryParse(heightCtrl.text.trim());
    final spo2 = int.tryParse(spo2Ctrl.text.trim());

    final vitals = VisitVitals(
      id: loadedVitals?.id ?? 0,
      visitId: visitId,
      bpSys: sys,
      bpDia: dia,
      heartRate: hr,
      respiratoryRate: rr, // سنصلح حفظها لاحقًا
      painScore: painScore.round(), // سنصلح حفظها لاحقًا
      temperature: temp,
      weight: wt,
      height: ht,
      spo2: spo2,
      createdAt: loadedVitals?.createdAt ?? DateTime.now(),
    );

    final repo = context.read<VisitsRepository>();
    debugPrint('VITALS JSON => ${vitals.toJson()}');
    await repo.saveVisitVitals(vitals);

    // 🔹 أعد التحميل من السيرفر حسب visitId
    final fresh = await repo.getVisitVitals(visitId);
    loadedVitals = fresh;

    if (fresh != null) {
      bpSysCtrl.text = fresh.bpSys?.toString() ?? '';
      bpDiaCtrl.text = fresh.bpDia?.toString() ?? '';
      hrCtrl.text = fresh.heartRate?.toString() ?? '';
      tempCtrl.text = fresh.temperature?.toString() ?? '';
      weightCtrl.text = fresh.weight?.toString() ?? '';
      heightCtrl.text = fresh.height?.toString() ?? '';
      spo2Ctrl.text = fresh.spo2?.toString() ?? '';
      painScore = (fresh.painScore ?? 0).toDouble();
      _recalcComputed();
    }

    setState(() {});

    if (mounted) {
      if (!_openingInvoice) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ العلامات الحيوية')),
        );
      }
    }
  }

  // =========================
  // SAVE VISIT
  // =========================
  Future<int?> saveVisitInternal({
    required bool closeAfterSave,
    bool showVitalsMessage = false, // 👈 تحكم بالرسالة
  }) async {
    if (saving) return null;

    if (_effectiveReadOnly) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذه الزيارة للقراءة فقط')),
      );
      return null;
    }

    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("يوجد حقول غير صحيحة في النموذج")),
      );
      debugPrint("❌ FORM INVALID");
      return null;
    }

    if (patientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم يتم اختيار مريض')),
      );
      return null;
    }

    setState(() => saving = true);

    try {
      final bpString = makeBpString();

      final visit = Visit(
        id: _currentVisit?.id,
        patientId: patientId!,
        patientName: selectedPatient?.fullName ?? _currentVisit?.patientName,
        visitDate: _currentVisit?.visitDate ?? DateTime.now(),
        complaint: complaintCtrl.text.trim().isNotEmpty
            ? complaintCtrl.text.trim()
            : "No complaint",
        reasonOfVisit: reasonCtrl.text.trim().isNotEmpty
            ? reasonCtrl.text.trim()
            : "General",
        diagnosis: diagnosisCtrl.text.trim().isNotEmpty
            ? diagnosisCtrl.text.trim()
            : "General diagnosis",
        medications: medicationsCtrl.text.trim().isNotEmpty
            ? medicationsCtrl.text.trim()
            : "None",
        notes: clinicalExamCtrl.text.trim().isNotEmpty
            ? clinicalExamCtrl.text.trim()
            : "No notes",
        clinicalExam: clinicalExamCtrl.text.trim().isNotEmpty
            ? clinicalExamCtrl.text.trim()
            : "Normal",
        radiology: radiologyCtrl.text.trim().isNotEmpty
            ? clinicalExamCtrl.text.trim()
            : "N/A",
        bp: bpString ?? "120/80",
        followUpDate: followUp,
        isNewVisit: isNewVisit,
        createdAt: _currentVisit?.createdAt,
      );

      final repo = context.read<VisitsRepository>();
      int? savedVisitId;

      if (_currentVisit == null || _currentVisit!.id == null) {
        final created = await VisitsApi.create(visit);
        if (created != null) {
          _currentVisit = created;
          _currentVisitId = created.id;
          savedVisitId = created.id;
        }
      } else {
        await repo.updateVisit(visit);
        savedVisitId = _currentVisit!.id;
      }

      if (savedVisitId != null) {
        await saveVitals(visitId: savedVisitId);

        final List<PickItemWithNotes> allItems = [
          ...visitItems,
          ...diagnosisItems,
          ...medicationsItems,
          ...investigationItems,
        ];

        debugPrint("========== MEDICAL ITEMS DEBUG ==========");
        debugPrint("Items count = ${allItems.length}");

        if (allItems.isNotEmpty) {
          // نحذف القديم فقط إذا عندنا عناصر جديدة
          final res =
              await ApiService.delete('/visit-medical-items/$savedVisitId');

          debugPrint("DELETING VISIT ID = $savedVisitId");
          debugPrint("DELETE STATUS = ${res.statusCode}");
          debugPrint("DELETE BODY = ${res.body}");

          // نرسل كل العناصر مرة واحدة
          await saveVisitMedicalItems(savedVisitId, allItems);
        } else {
          debugPrint("⚠️ NO MEDICAL ITEMS TO SAVE — SKIPPING DELETE & POST");
        }

        if (showVitalsMessage && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ العلامات الحيوية')),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم حفظ الزيارة لكن لم يصل رقم الزيارة من السيرفر.'),
            ),
          );
        }
      }

      if (closeAfterSave && mounted) {
        Navigator.pop(context, true);
      }

      return savedVisitId;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String? makeBpString() {
    final sys = bpSysCtrl.text.trim();
    final dia = bpDiaCtrl.text.trim();
    if (sys.isEmpty && dia.isEmpty) return null;
    if (sys.isNotEmpty && dia.isNotEmpty) return '$sys/$dia';
    if (sys.isNotEmpty) return '$sys/';
    return '/$dia';
  }

  Future<void> saveVisit() async {
    await saveVisitInternal(
      closeAfterSave: false,
      showVitalsMessage: true, // ✅ تظهر الرسالة
    );
  }

  Future<void> saveVisitAndOpenInvoice() async {
    _openingInvoice = true;
    final id = await saveVisitInternal(
      closeAfterSave: false,
      showVitalsMessage: false, // ❌ لا رسالة
    );
    _openingInvoice = false;
    if (!mounted || id == null) return;
    _openInvoicePanel(id);

    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لم يتم الحصول على رقم زيارة لفتح الفاتورة')),
      );
      return;
    }

    try {
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Route الفاتورة غير معروف. عدّل /billing/new إلى route الصحيح.'),
        ),
      );
    }
  }

  Future<void> saveVisitMedicalItems(
    int visitId,
    List<PickItemWithNotes> items,
  ) async {
    if (items.isEmpty) {
      debugPrint("⚠️ NO MEDICAL ITEMS TO SAVE");
      return;
    }

    debugPrint("========== MEDICAL ITEMS DEBUG ==========");
    debugPrint("Items count = ${items.length}");

    final list = items
        .map((e) => {
              "visitId": visitId,
              "itemId": e.id,
              "section": e.section,
              "name": e.name,
              "notes": e.note,
            })
        .toList();

    debugPrint("SENDING LIST:");
    debugPrint(const JsonEncoder.withIndent("  ").convert(list));

    await ApiService.post(
      '/visit-medical-items',
      data: list,
    );

    debugPrint("========== DONE SENDING MEDICAL ITEMS ==========");
  }

  // =========================
  // HEADER (Medical)
  // =========================
  PreferredSizeWidget _buildMedicalAppBar(bool edit) {
    return AppBar(
      toolbarHeight: 64,
      titleSpacing: 16,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () {
          Navigator.of(context).pushNamedAndRemoveUntil(
            AppRoutes.dashboard,
            (route) => false,
          );
        },
      ),
      title: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Open Visit',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              if (widget.visit != null)
                Text(
                  'Visit #${widget.visit!.id}',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
            ],
          ),
        ],
      ),
      actions: const [
        Icon(Icons.notifications_outlined),
        SizedBox(width: 12),
        Icon(Icons.notifications_active),
        SizedBox(width: 12),
        Icon(Icons.person_outline),
        SizedBox(width: 12),
        Icon(Icons.menu),
        SizedBox(width: 16),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TabBar(
            controller: tabController,
            isScrollable: true,
            tabs: const [
              Tab(text: 'Patient & Visit'),
              Tab(text: 'Vitals'),
              Tab(text: 'History'),
              Tab(text: 'Diagnosis'),
              Tab(text: 'Medications'),
              Tab(text: 'Follow-up'),
              Tab(text: 'Investigations'),
              Tab(text: 'Visit Summary'),
              Tab(text: 'Attachments'),
              Tab(text: 'Previous Visits'),
            ],
          ),
        ),
      ),
    );
  }

  // =========================
  // Attachments: load/upload/delete
  // =========================
  Future<void> _ensureFilesLoaded() async {
    if (_filesInited) return;
    _filesInited = true;
    await _loadFiles();
  }

  Future<void> _loadFiles() async {
    final pid = patientId;
    if (pid == null) {
      setState(() {
        _files = [];
        _filesLoading = false;
      });
      return;
    }

    setState(() => _filesLoading = true);
    try {
      final list = await _filesRepo.getFiles(patientId: pid);
      if (!mounted) return;
      setState(() => _files = list);
    } catch (_) {
      if (!mounted) return;
      setState(() => _files = []);
    } finally {
      if (mounted) setState(() => _filesLoading = false);
    }
  }

  Future<void> _pickAndUploadFile() async {
    if (_effectiveReadOnly) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('قراءة فقط: لا يمكن رفع ملفات')),
      );
      return;
    }

    final pid = patientId;
    if (pid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر المريض أولاً')),
      );
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );

    if (result == null || result.files.single.path == null) return;

    final file = File(result.files.single.path!);

    try {
      await _filesRepo.uploadFile(patientId: pid, file: file);
      await _loadFiles();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم رفع الملف ✅')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('فشل رفع الملف')),
      );
    }
  }

  Future<void> _deleteFile(FileAttachment f) async {
    if (_effectiveReadOnly) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('قراءة فقط: لا يمكن حذف ملفات')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("حذف ملف"),
        content: Text("هل تريد حذف الملف: ${f.originalName} ؟"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("إلغاء"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("حذف"),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await _filesRepo.deleteFile(f.id);
      await _loadFiles();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف الملف ✅')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("فشل حذف الملف")),
      );
    }
  }

  // =========================
  // Timeline load
  // =========================
  Future<void> _loadPreviousVisitsTimeline() async {
    final pid = patientId;
    if (pid == null) {
      setState(() => _previousVisits = []);
      return;
    }
    if (_timelineLoading) return;

    setState(() => _timelineLoading = true);
    try {
      final repo = context.read<VisitsRepository>();
      final list = await repo.getVisits(patientId: pid);

      // استبعاد الزيارة الحالية لو موجودة
      final currentId = _currentVisit?.id;
      final prev = list.where((v) => v.id != null && v.id != currentId).toList();

      // ترتيب زمني تنازلي
      prev.sort((a, b) {
        final da = a.visitDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.visitDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da);
      });

      if (!mounted) return;
      setState(() => _previousVisits = prev);
    } catch (_) {
      if (!mounted) return;
      setState(() => _previousVisits = []);
    } finally {
      if (mounted) setState(() => _timelineLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.visit != null;
    debugPrint("READONLY = ${widget.readOnly}, SAVING = $saving");

    return WillPopScope(
      onWillPop: () async {
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/dashboard',
          (route) => false,
        );
        return false;
      },
      child: Scaffold(
        appBar: _buildMedicalAppBar(edit),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(context, false),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  onPressed: (saving || _effectiveReadOnly)
                      ? null
                      : () async {
                          setState(() {
                            isNewVisit = false;
                          });

                          final id =
                              await saveVisitInternal(closeAfterSave: true);

                          if (!mounted) return;

                          if (id != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('تم إنهاء الزيارة ✅')),
                            );
                          }
                        },
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Finish Visit'),
                ),
                ElevatedButton.icon(
                  onPressed: (saving || _effectiveReadOnly)
                      ? null
                      : () async {
                          final id =
                              await saveVisitInternal(closeAfterSave: false);
                          if (!mounted) return;

                          if (id != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(edit
                                    ? 'تم حفظ التعديل ✅'
                                    : 'تم حفظ الزيارة ✅'),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.save),
                  label: const Text('حفظ'),
                ),
                OutlinedButton.icon(
                  onPressed: (saving || _effectiveReadOnly)
                      ? null
                      : () async {
                          final visitId = _currentVisitId;
                          if (visitId == null) return;

                          final billingRepo =
                              context.read<BillingRepository>();

                          final existingBill =
                              await billingRepo.getBillByVisitId(visitId);

                          if (!mounted) return;

                          setState(() {
                            _invoiceVisitId = visitId;
                            _invoiceBilling = existingBill;
                            _invoiceOpen = true;
                          });
                        },
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('فاتورة'),
                ),
              ],
            ),
          ),
        ),
        body: Row(
          children: [
            // ================= الزيارة =================
            Expanded(
              child: Material(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: TabBarView(
                      controller: tabController,
                      children: [
                        // 0
                        TabPatientVisit(
                          visit: widget.visit,
                          readOnly: _effectiveReadOnly,
                          selectedPatient: selectedPatient,
                          patientsFuture: _patientsFuture,
                          patientsCache: _patientsCache,
                          patientSearchCtrl: patientSearchCtrl,
                          onPatientSelected: (p) {
                            patientId = p.id;
                            selectedPatient = p;
                            patientSearchCtrl.text =
                                '${p.fullName} (${p.fileNumber ?? "-"} | ${p.phone ?? "-"})';
                            _filesInited = false;
                            _files = [];
                            _previousVisits = [];
                            setState(() {});
                          },
                          onPatientsReload: (list) {
                            setState(() {
                              _patientsCache = list;
                              _patientsFuture = Future.value(list);
                            });
                          },
                          getPatientId: () => patientId,
                          complaintCtrl: complaintCtrl,
                          reasonCtrl: reasonCtrl,
                        ),

                        // 1
                        TabVitals(
                          visitId: _currentVisitId,
                          vitalsLoading: vitalsLoading,
                          vitalsLoadedOnce: vitalsLoadedOnce,
                          bpSysCtrl: bpSysCtrl,
                          bpDiaCtrl: bpDiaCtrl,
                          hrCtrl: hrCtrl,
                          tempCtrl: tempCtrl,
                          rrCtrl: rrCtrl,
                          spo2Ctrl: spo2Ctrl,
                          weightCtrl: weightCtrl,
                          heightCtrl: heightCtrl,
                          bmi: bmi,
                          map: map,
                          painScore: painScore,
                          onPainChanged: (v) => setState(() => painScore = v),
                        ),

                        // 2
                        (_currentVisitId == null)
                            ? const Center(child: Text('احفظ الزيارة أولاً'))
                            : TabHistoryClean(
                                visitId: _currentVisitId!,
                                onChanged: (items) => visitItems = items,
                              ),

                        // 3
                        (_currentVisitId == null)
                            ? const Center(child: Text('احفظ الزيارة أولاً'))
                            : TabAssessment(
                                visitId: _currentVisitId!,
                                onDiagnosisChanged: (list) =>
                                    diagnosisItems = list,
                                medicationsCtrl: medicationsCtrl,
                              ),

                        // 4
                        (_currentVisitId == null)
                            ? const Center(child: Text('احفظ الزيارة أولاً'))
                            : TabMedications(
                                visitId: _currentVisitId!,
                                onMedicationsChanged: (list) =>
                                    medicationsItems = list,
                              ),

                        // 5
                        (_currentVisitId == null)
                            ? const Center(child: Text('احفظ الزيارة أولاً'))
                            : TabFollowUp(visitId: _currentVisitId!),

                        // 6
                        (_currentVisitId == null)
                            ? const Center(child: Text('احفظ الزيارة أولاً'))
                            : TabInvestigations(
                                visitId: _currentVisitId!,
                                onChanged: (items) =>
                                    investigationItems = items,
                              ),

                        // 7
                        TabVisitSummary(
                          patient: selectedPatient,
                          visit: widget.visit,
                          complaint: complaintCtrl.text.trim(),
                          reason: reasonCtrl.text.trim(),
                          diagnosisItems: diagnosisItems,
                          medicationsItems: medicationsItems,
                          historyItems: [
                            ...visitItems,
                            ...investigationItems,
                          ],
                          followUp: followUp,
                        ),

                        // 8
                        _AttachmentsTab(
                          readOnly: _effectiveReadOnly,
                          patientId: patientId,
                          patientName: selectedPatient?.fullName ??
                              widget.visit?.patientName,
                          loading: _filesLoading,
                          files: _files,
                          onRefresh: _loadFiles,
                          onPickUpload: _pickAndUploadFile,
                          onDelete: _deleteFile,
                        ),

                        // 9
                        _PreviousVisitsTimelineTab(
                          loading: _timelineLoading,
                          patientId: patientId,
                          visits: _previousVisits,
                          onOpenVisit: (v) async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => OpenVisitScreenV2(
                                  visit: v,
                                  readOnly: false,
                                  initialPatient: selectedPatient,
                                ),
                              ),
                            );
                            _loadPreviousVisitsTimeline();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ================= الفاتورة =================
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: _invoiceOpen ? 520 : 0,
              child: _invoiceOpen
                  ? Material(
                      elevation: 8,
                      child: Column(
                        children: [
                          Container(
                            height: 52,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                const Icon(Icons.receipt_long),
                                const SizedBox(width: 8),
                                Text(
                                  'فاتورة للزيارة #${_invoiceVisitId ?? ""}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800),
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: _closeInvoicePanel,
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: BillingFormScreen(
                              visitId: _invoiceVisitId!,
                              billing: _invoiceBilling,
                              embedded: true,
                              onDone: () {
                                _closeInvoicePanel();
                              },
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _PatientHeader extends StatelessWidget {
  final Patient? patient;
  final int? patientId;
  final Visit? visit;
  final bool readOnly;

  const _PatientHeader({
    required this.patient,
    required this.patientId,
    required this.visit,
    required this.readOnly,
  });

  @override
  Widget build(BuildContext context) {
    final name = patient?.fullName ?? visit?.patientName ?? '— اختر المريض —';
    final fileNo = patient?.fileNumber ?? '—';
    final phone = patient?.phone ?? '—';
    final gender = (patient?.gender ?? '—').toString();
    final age = patient?.age?.toString() ?? '—';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Container(
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(
            color: Theme.of(context).dividerColor.withOpacity(0.3),
          ),
        ),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 18,
              child: Text(
                name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),

            const SizedBox(width: 10),

            // Info
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _infoChip(Icons.badge, 'File $fileNo'),
                      _infoChip(Icons.cake, 'Age $age'),
                      _infoChip(Icons.wc, gender),
                      _infoChip(Icons.phone, phone),
                    ],
                  ),
                ],
              ),
            ),

            // Status
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: readOnly
                    ? Colors.orange.withOpacity(0.15)
                    : Colors.green.withOpacity(0.12),
                border: Border.all(
                  color: readOnly ? Colors.orange : Colors.green,
                ),
              ),
              child: Text(
                readOnly ? 'READ' : 'ACTIVE',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: readOnly ? Colors.orange : Colors.green,
                  fontSize: 11,
                ),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.grey.withOpacity(0.12),
        border: Border.all(color: Colors.grey.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

Widget _miniInfo(IconData icon, String text) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14),
      const SizedBox(width: 4),
      Text(
        text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ],
  );
}

class _AttachmentsTab extends StatelessWidget {
  final bool readOnly;
  final int? patientId;
  final String? patientName;

  final bool loading;
  final List<FileAttachment> files;

  final VoidCallback onRefresh;
  final VoidCallback onPickUpload;
  final void Function(FileAttachment f) onDelete;

  const _AttachmentsTab({
    required this.readOnly,
    required this.patientId,
    required this.patientName,
    required this.loading,
    required this.files,
    required this.onRefresh,
    required this.onPickUpload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (patientId == null) {
      return const Center(child: Text('اختر المريض أولاً لعرض الملفات'));
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Attachments — ${patientName ?? ""}',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'Upload',
              onPressed: readOnly ? null : onPickUpload,
              icon: const Icon(Icons.upload_file),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : files.isEmpty
                  ? const Center(child: Text('لا يوجد ملفات'))
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: GridView.builder(
                        itemCount: files.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.85,
                        ),
                        itemBuilder: (_, i) {
                          final f = files[i];

                          return InkWell(
                            onTap: () async {
                              if (f.url.isEmpty) return;
                              final uri = Uri.parse(f.url);
                              if (await canLaunchUrl(uri)) {
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                            },
                            child: Card(
                              elevation: 2,
                              child: Column(
                                children: [
                                  Expanded(
                                    child: f.url.isNotEmpty
                                        ? (f.contentType.startsWith('image/')
                                            ? Image.network(
                                                f.url,
                                                fit: BoxFit.cover,
                                                width: double.infinity,
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(
                                                        Icons.broken_image,
                                                        size: 48),
                                              )
                                            : f.contentType ==
                                                    'application/pdf'
                                                ? const Center(
                                                    child: Icon(
                                                      Icons.picture_as_pdf,
                                                      size: 56,
                                                      color: Colors.red,
                                                    ),
                                                  )
                                                : const Center(
                                                    child: Icon(
                                                        Icons.insert_drive_file,
                                                        size: 48),
                                                  ))
                                        : const Center(
                                            child: Icon(
                                                Icons.insert_drive_file,
                                                size: 48),
                                          ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      f.originalName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: IconButton(
                                      icon: const Icon(Icons.delete,
                                          color: Colors.red),
                                      onPressed: readOnly
                                          ? null
                                          : () => onDelete(f),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

Future<void> onPickUploadFromPath(BuildContext context, String path) async {
  final file = File(path);
  try {
    final repo = context.read<FilesRepository>();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم رفع الملف ✅')),
    );
  } catch (_) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('فشل رفع الملف')),
    );
  }
}

class _PreviousVisitsTimelineTab extends StatelessWidget {
  final bool loading;
  final int? patientId;
  final List<Visit> visits;
  final void Function(Visit v) onOpenVisit;

  const _PreviousVisitsTimelineTab({
    required this.loading,
    required this.patientId,
    required this.visits,
    required this.onOpenVisit,
  });

  @override
  Widget build(BuildContext context) {
    if (patientId == null) {
      return const Center(child: Text('اختر المريض أولاً لعرض الزيارات السابقة'));
    }

    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (visits.isEmpty) {
      return const Center(child: Text('لا يوجد زيارات سابقة'));
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 10),
      itemCount: visits.length,
      itemBuilder: (_, i) {
        final v = visits[i];
        final date = v.visitDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dateStr = date.toIso8601String().split('T')[0];

        final title = (v.diagnosis ?? '').trim().isEmpty
            ? (v.complaint ?? 'Visit')
            : v.diagnosis;

        return _TimelineTile(
          isFirst: i == 0,
          isLast: i == visits.length - 1,
          date: dateStr,
          title: title ?? 'Visit',
          subtitle: _compactSubtitle(v),
          onTap: () => onOpenVisit(v),
        );
      },
    );
  }

  static String _compactSubtitle(Visit v) {
    final parts = <String>[];

    final c = (v.complaint ?? '').trim();
    if (c.isNotEmpty) parts.add('C: $c');

    final bp = (v.bp ?? '').trim();
    if (bp.isNotEmpty) parts.add('BP: $bp');

    final hr = (v.hr ?? '').trim();
    if (hr.isNotEmpty) parts.add('HR: $hr');

    final t = (v.temp ?? '').trim();
    if (t.isNotEmpty) parts.add('Temp: $t');

    return parts.isEmpty ? '—' : parts.join('   •   ');
  }
}

class _TimelineTile extends StatelessWidget {
  final bool isFirst;
  final bool isLast;
  final String date;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _TimelineTile({
    required this.isFirst,
    required this.isLast,
    required this.date,
    required this.title,
    this.subtitle = '',
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final lineColor = Theme.of(context).dividerColor.withOpacity(0.6);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 26,
              child: Column(
                children: [
                  if (!isFirst)
                    Container(height: 16, width: 2, color: lineColor)
                  else
                    const SizedBox(height: 16),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(width: 2, color: lineColor),
                    )
                  else
                    const SizedBox(height: 24),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            date,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          const Spacer(),
                          const Icon(Icons.open_in_new, size: 18),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 14),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilePreviewScreen extends StatelessWidget {
  final FileAttachment file;

  const _FilePreviewScreen({required this.file});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(file.originalName)),
      body: Center(
        child: file.contentType.startsWith('image/')
            ? InteractiveViewer(
                child: Image.network(file.url),
              )
            : file.contentType == 'application/pdf'
                ? Center(
                    child: Text(
                      'PDF: ${file.originalName}',
                      style: const TextStyle(fontSize: 18),
                    ),
                  )
                : const Text('نوع الملف غير مدعوم للعرض'),
      ),
    );
  }
}
