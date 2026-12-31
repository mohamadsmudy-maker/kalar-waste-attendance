// lib/screens/worker_profile_screen.dart
//
// 🪪 پرۆفایلی کرێکار:
//   • سەرپەرشتیار: وێنە، پیشە (کرێکار/شۆفێر)، مۆبایل، ڕۆژی دامەزراندن، شەفت و مووچە،
//     زانیاری کەسی (کارتی نیشتمانی، لەدایکبوون، ناونیشان، کەسی پەیوەندی)،
//     خانەی زیادە (هەر شتێکی تر)، و بەڵگەنامەکان (وێنەی کارتی نیشتمانی، ...).
//   • چاودێر: تەنها وێنە، ناو، پیشە، مۆبایل و شەفت.
//   • کرێکار خۆی: زانیارییەکانی کار دەبینێت بەڵام ناتوانێت بیگۆڕێت.
//   • ژمارەی کارتی نیشتمانی، ڕۆژی دامەزراندن، ناونیشان، بەڵگەنامەکان و وێنەی بەراورد
//     تەنها بۆ سەرپەرشتیارە؛ کرێکار خۆی تەنها ناو، مۆبایل و ڕۆژی لەدایکبوونی دەبینێت.
import '../theme.dart';
import '../widgets/pro_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/admin_tools.dart';
import '../services/attendance_service.dart';
import '../services/digits.dart';
import '../services/documents_pdf.dart';
import '../services/file_export.dart';
import '../services/badge_pdf.dart';
import '../services/same_person.dart';
import '../services/staff_list_excel.dart' show staffPlace;
import '../services/staff_tools.dart';
import 'admin/audit_screen.dart';
import 'admin/same_person_card.dart';
import 'attendance_widgets.dart';
import 'doc_print.dart';
import 'pay_history_card.dart';
import '../services/pay_history.dart';
import 'worker_month_screen.dart';
import '../widgets/identity_qr.dart';
import '../widgets/att_alert.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_window.dart';

enum ProfileMode { admin, supervisor, self }

/// بەڵگەنامە باوەکان بۆ هەڵبژاردنی خێرا
const _docTitles = [
  'کارتی نیشتمانی',
  'کارتی زانیاری',
  'کارتی دەنگدان',
  'مۆڵەتی شۆفێری',
  'فۆرمی خۆراک',
  'گرێبەستی کار',
  'بڕوانامە',
];

/// بەڵگەنامەی دوو ڕوو: پێشەوە و پشتەوە یەک لە دوای یەک وێنەیان دەگیرێت و پێکەوە پیشان دەدرێن
const _twoSided = {'کارتی نیشتمانی', 'کارتی زانیاری', 'کارتی دەنگدان', 'مۆڵەتی شۆفێری'};
const _front = ' - پێشەوە', _back = ' - پشتەوە';

/// «کارتی نیشتمانی - پێشەوە» ← (کارتی نیشتمانی، 0)؛ «... - پشتەوە» ← 1؛ بێ ڕوو ← null
(String, int?) _docSide(String title) {
  if (title.endsWith(_front)) return (title.substring(0, title.length - _front.length), 0);
  if (title.endsWith(_back)) return (title.substring(0, title.length - _back.length), 1);
  return (title, null);
}

class WorkerProfileScreen extends StatefulWidget {
  const WorkerProfileScreen({
    super.key,
    required this.workerId,
    required this.mode,
    this.teams = const [],
    this.shifts = const [],
    this.shiftHours = const {},
    this.loader,
    this.accountLoader,
    this.payLoader,
    this.staffLoader,
    this.initialTab = 0,
  });

  /// تابی سەرەتا (سەرپەرشتیار): ٠ کار و مووچە، ١ زانیاری، ٢ بەڵگەنامە، ٣ ئەکاونت و QR
  final int initialTab;

  /// بۆ تاقیکردنەوە: مێژووی مووچە
  final Future<List<PayMonth>> Function()? payLoader;

  /// کاتی کاری هەر شەفتێک (کرێکار بۆ خۆی): key ← "5:00 ب.ن – 1:00 د.ن"
  final Map<String, String> shiftHours;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<(AttWorker?, WorkerPrivate?, List<WorkerDocument>)> Function()? loader;

  /// بۆ تاقیکردنەوە: ئەکاونتی ئەپ
  final Future<Map<String, dynamic>?> Function()? accountLoader;

  /// بۆ تاقیکردنەوە: جل و ئامێر
  final Future<List<Equipment>> Function()? staffLoader;

  final int workerId;
  final ProfileMode mode;
  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<WorkerProfileScreen> createState() => _WorkerProfileScreenState();
}

class _WorkerProfileScreenState extends State<WorkerProfileScreen> {
  AttWorker? _w;
  List<WorkerDocument> _docs = const [];

  /// 🏖 مۆڵەتی ئەمساڵ و 👕 جل و ئامێر
  List<Equipment> _equip = const [];
  bool _error = false;
  bool _saving = false;
  bool _dirty = false;

  /// تابی هەڵبژێردراو (سەرپەرشتیار): ٠ کار و مووچە، ١ زانیاری، ٢ بەڵگەنامە، ٣ ئەکاونت
  late int _tab = widget.initialTab;

  /// ئەکاونتی ئەپ (تەنها سەرپەرشتیار): {login, role, device_bound}، null = نییە
  Map<String, dynamic>? _account;
  bool _accountLoaded = false;

  // سەرپەرشتیار: خانەکان
  final _phone = TextEditingController();
  final _nationalId = TextEditingController();
  final _address = TextEditingController();
  final _emName = TextEditingController();
  final _emPhone = TextEditingController();
  final _title = TextEditingController();
  final _food = TextEditingController();
  final _group = TextEditingController();
  String _job = 'worker';
  bool _hasPhone = true;
  bool _foreign = false;
  String _payMode = 'attendance';
  DateTime? _hireDate;
  DateTime? _birthDate;
  final List<(TextEditingController, TextEditingController)> _extra = [];

  bool get _admin => widget.mode == ProfileMode.admin;
  bool get _private => widget.mode != ProfileMode.supervisor;

  /// کرێکار بۆ خۆی: تەنها ناو، مۆبایل، ڕۆژی لەدایکبوون و شەفتەکانی دەبینێت
  bool get _self => widget.mode == ProfileMode.self;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _phone,
      _title,
      _food,
      _group,
      _nationalId,
      _address,
      _emName,
      _emPhone,
      for (final (a, b) in _extra) ...[a, b],
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      // هەموویان پێکەوە: هەر یەکێک گەشتێکی تەواوە بۆ سێرڤەر
      Future<(AttWorker?, WorkerPrivate?, List<WorkerDocument>)> person() async {
        if (widget.loader case final load?) return load();
        return (
          AttendanceService.worker(widget.workerId),
          _admin
              ? AttendanceService.workerPrivate(widget.workerId)
              : _self
                  ? AttendanceService.myBirthDate().then<WorkerPrivate?>((d) => WorkerPrivate(birthDate: d))
                  : Future<WorkerPrivate?>.value(),
          _admin ? AttendanceService.documents(widget.workerId) : Future.value(const <WorkerDocument>[]),
        ).wait;
      }

      Future<void> account() async {
        if (!_admin || (widget.loader != null && widget.accountLoader == null)) return;
        try {
          _account = await (widget.accountLoader ?? () => AccountService.accountOf(widget.workerId))();
        } catch (e) {
          debugPrint('⚠️ account: $e');
        }
        _accountLoaded = true;
      }

      Future<void> equipment() async {
        if (widget.loader != null && widget.staffLoader == null) return;
        try {
          _equip = widget.staffLoader != null
              ? await widget.staffLoader!()
              : _admin
                  ? await Equipment.list(widget.workerId)
                  : const <Equipment>[];
        } catch (e) {
          debugPrint('⚠️ staff tools: $e');
        }
      }

      final ((w, p, docs), _, _) = await (person(), account(), equipment()).wait;
      if (!mounted) return;
      setState(() {
        _w = w;
        _docs = docs;
        _phone.text = w?.phone ?? '';
        _job = w?.job ?? 'worker';
        _hasPhone = w?.hasPhone ?? true;
        _foreign = w?.foreignWorker ?? false;
        _payMode = w?.payMode ?? 'attendance';
        _title.text = w?.title ?? '';
        _food.text = (w?.foodAllowance ?? 0) == 0 ? '' : '${w!.foodAllowance.round()}';
        _group.text = w?.payrollGroup ?? '';
        _hireDate = w?.hireDate;
        _nationalId.text = p?.nationalId ?? '';
        _birthDate = p?.birthDate;
        _address.text = p?.address ?? '';
        _emName.text = p?.emergencyName ?? '';
        _emPhone.text = p?.emergencyPhone ?? '';
        _extra
          ..clear()
          ..addAll([
            for (final (l, v) in p?.extra ?? const <(String, String)>[])
              (TextEditingController(text: l), TextEditingController(text: v)),
          ]);
        _dirty = false;
      });
    } catch (e) {
      debugPrint('⚠️ profile: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// بۆ نموونە بەیانیان شۆفێری کابیسە، ئێواران کرێکاری ناوبازاڕ
  Future<void> _setShiftTeam(String shift, String? team) async {
    final w = _w;
    if (w == null) return;
    try {
      await AttendanceService.setShiftTeam(w.id, shift, team);
      if (mounted) attSnack(context, 'تیمی ${_shiftName(shift)} گۆڕا ✅');
      await _load();
    } catch (e) {
      debugPrint('⚠️ shift team: $e');
      if (mounted) attSnack(context, 'نەگۆڕا', ok: false);
    }
  }

  void _changed() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    final w = _w;
    if (w == null) return;
    final food = _food.text.trim().isEmpty ? 0 : parseDinar(_food.text);
    if (food == null) return attSnack(context, 'دەرماڵەی خواردن ژمارە نییە', ok: false);
    setState(() => _saving = true);
    try {
      await AttendanceService.saveWorkerProfile(
        w.id,
        job: _job,
        hireDate: _hireDate,
        phone: _phone.text,
        hasPhone: _hasPhone,
        foreignWorker: _foreign,
        title: _title.text,
        foodAllowance: food,
        payrollGroup: _group.text,
        payMode: _payMode,
      );
      await AttendanceService.saveWorkerPrivate(
        w.id,
        WorkerPrivate(
          nationalId: _nationalId.text,
          birthDate: _birthDate,
          address: _address.text,
          emergencyName: _emName.text,
          emergencyPhone: _emPhone.text,
          extra: [for (final (l, v) in _extra) (l.text, v.text)],
        ),
      );
      if (mounted) attSnack(context, 'پاشەکەوت کرا ✅');
      await _load();
    } catch (e) {
      debugPrint('⚠️ save profile: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// وێنە لە کامێرا یان گەلەری
  Future<XFile?> _pickImage({required bool document, String? title}) async {
    final source = await showAppWindow<ImageSource>(
      context,
      maxWidth: 480,
      (ctx) => AppWindow(
        title: title ?? 'وێنە',
        subtitle: 'وێنەکە لە کوێوە بێت؟',
        icon: Icons.add_a_photo_rounded,
        children: [
          AppWindowAction(
            icon: Icons.photo_camera_rounded,
            title: 'کامێرا',
            subtitle: 'ئێستا وێنەی بگرە',
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          AppWindowAction(
            icon: Icons.photo_library_rounded,
            color: attBlue,
            title: 'گەلەری',
            subtitle: 'لە وێنەکانی ئامێرەکە هەڵبژێرە',
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    );
    if (source == null) return null;
    try {
      return await ImagePicker().pickImage(
        source: source,
        // بەڵگەنامە دەبێت بخوێندرێتەوە؛ وێنەی پرۆفایل بچووکتر
        maxWidth: document ? 1800 : 800,
        imageQuality: document ? 85 : 75,
      );
    } catch (e) {
      debugPrint('⚠️ pick image: $e');
      if (mounted) attSnack(context, 'وێنە هەڵنەبژێردرا', ok: false);
      return null;
    }
  }

  Future<void> _changePhoto() async {
    final w = _w;
    if (w == null) return;
    final x = await _pickImage(document: false);
    if (x == null) return;
    setState(() => _saving = true);
    try {
      await AttendanceService.setWorkerPhoto(w.id, await x.readAsBytes(), oldPath: w.photo);
      await _load();
    } catch (e) {
      debugPrint('⚠️ photo: $e');
      if (mounted) attSnack(context, 'وێنەکە بار نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// بەڵگەنامەکان: دوو ڕووەکان پێکەوە (ناو، پێشەوە، پشتەوە) و ئەوانی تر بە تەنها
  (List<(String, WorkerDocument?, WorkerDocument?)>, List<WorkerDocument>) _docGroups(List<WorkerDocument> docs) {
    final pairs = <String, List<WorkerDocument?>>{};
    final singles = <WorkerDocument>[];
    for (final d in docs) {
      final (name, side) = _docSide(d.title);
      if (side == null) {
        singles.add(d);
        continue;
      }
      final p = pairs.putIfAbsent(name, () => [null, null]);
      if (p[side] != null) {
        singles.add(d); // دووبارە: وەک بەڵگەنامەیەکی جیا
      } else {
        p[side] = d;
      }
    }
    return ([for (final e in pairs.entries) (e.key, e.value[0], e.value[1])], singles);
  }

  /// 👪 بەڵگەنامەکان بەپێی خاوەن: خۆی، پاشان هاوسەر، منداڵەکان، باوک، دایک، تر
  List<(WorkerDocument, List<WorkerDocument>)> _docOwners() {
    final m = <String, List<WorkerDocument>>{};
    for (final d in _docs) {
      m.putIfAbsent(d.ownerKey, () => []).add(d);
    }
    final order = WorkerDocument.relations.keys.toList();
    final l = [for (final v in m.values) (v.first, v)]
      ..sort((a, b) {
        final c = order.indexOf(a.$1.relation).compareTo(order.indexOf(b.$1.relation));
        return c != 0 ? c : a.$1.person.compareTo(b.$1.person);
      });
    return l;
  }

  /// 🖨 هەموو بەڵگەنامەکان بە PDF ی A4 بۆ چاپ
  Future<void> _printDocuments() async {
    final w = _w;
    if (w == null || _docs.isEmpty) return;
    final owners = [for (final (o, _) in _docOwners()) (o.ownerKey, o.ownerLabel)];
    final choice = await showDocPrintPicker(context, kinds: docKinds(_docs, count: (k) => _docs.where((d) => docBaseTitle(d.title) == k).map((d) => d.ownerKey).toSet().length), owners: owners);
    if (choice == null || !mounted) return;
    final picked = _docs
        .where((d) => choice.kinds.contains(docBaseTitle(d.title)) && (owners.length <= 1 || choice.owners.contains(d.ownerKey)))
        .toList();
    if (picked.isEmpty) return;
    setState(() => _saving = true);
    try {
      final bytes = <String, Uint8List>{};
      await Future.wait([
        for (final d in picked)
          AttendanceService.docBytes(d.path).then((b) => bytes[d.path] = b).catchError((Object e) {
            debugPrint('⚠️ doc bytes: $e');
            return Uint8List(0);
          }),
      ]);
      bytes.removeWhere((_, b) => b.isEmpty);
      Uint8List? photo;
      if (w.photo != null) {
        try {
          photo = await AttendanceService.docBytes(w.photo!);
        } catch (_) {}
      }
      final pdf = await DocumentsPdf.build(
        name: w.name,
        subtitle: [w.jobName, staffPlace(w, _teamName)].where((x) => x.isNotEmpty).join(' • '),
        photo: photo,
        owners: DocumentsPdf.group(picked, bytes),
      );
      await exportFile(pdf, 'بەڵگەنامەکانی_${w.name}.pdf', mime: 'application/pdf', subject: 'بەڵگەنامەکانی ${w.name}');
      if (mounted && bytes.length < picked.length) {
        attSnack(context, '${picked.length - bytes.length} وێنە بار نەکرا و لە PDF ـەکەدا نییە', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addDocument() async {
    final w = _w;
    if (w == null) return;
    final known = {for (final d in _docs) if (d.relation.isNotEmpty) d.ownerKey: (d.relation, d.person)}.values.toList();
    final picked = await showDialog<(String, String, String)>(context: context, builder: (_) => _DocTitleDialog(known: known));
    if (picked == null || picked.$1.trim().isEmpty || !mounted) return;
    final (title, relation, person) = picked;
    final two = _twoSided.contains(title);
    final x = await _pickImage(document: true, title: two ? '1/2 — پێشەوەی $title' : null);
    if (x == null || !mounted) return;
    // دوو ڕوو: پاشان پشتەوە (ئەگەر پاشگەز بووەوە، تەنها پێشەوە هەڵدەگیرێت)
    final back = two ? await _pickImage(document: true, title: '2/2 — پشتەوەی $title') : null;
    if (!mounted) return;
    setState(() => _saving = true);
    try {
      await AttendanceService.addDocument(w.id, two ? '$title$_front' : title, await x.readAsBytes(),
          relation: relation, person: person);
      if (back != null) {
        await AttendanceService.addDocument(w.id, '$title$_back', await back.readAsBytes(), relation: relation, person: person);
      }
      final docs = await AttendanceService.documents(w.id);
      if (mounted) setState(() => _docs = docs);
    } catch (e) {
      debugPrint('⚠️ document: $e');
      if (mounted) attSnack(context, 'بەڵگەنامەکە بار نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteDocument(List<WorkerDocument> ds) async {
    final d = ds.first;
    final name = '${_docSide(d.title).$1}${d.relation.isEmpty ? '' : ' (${d.ownerLabel})'}';
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text(ds.length > 1 ? 'سڕینەوەی «$name» (هەردوو ڕوو)؟' : 'سڕینەوەی «${d.title}»؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('سڕینەوە'),
            ),
          ],
        ),
      ),
    );
    if (yes != true) return;
    try {
      for (final x in ds) {
        await AttendanceService.deleteDocument(x);
      }
      final ids = {for (final x in ds) x.id};
      setState(() => _docs = _docs.where((x) => !ids.contains(x.id)).toList());
    } catch (e) {
      if (mounted) attSnack(context, 'نەسڕایەوە', ok: false);
    }
  }

  Future<void> _editShifts() async {
    final w = _w;
    if (w == null) return;
    final f = await showWorkerForm(
      context,
      title: 'ناو، شەفت و مووچە',
      shifts: widget.shifts,
      withSalary: true,
      initial: AttWorkerForm(name: w.name, phone: _phone.text, note: w.note, shifts: w.shifts, job: _job),
    );
    if (f == null) return;
    try {
      await AttendanceService.saveWorker(
        id: w.id,
        team: w.team,
        name: f.name,
        phone: f.phone,
        note: f.note,
        job: f.job,
        shifts: f.shifts,
      );
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
  }

  Future<DateTime?> _pickDate(DateTime? current, {required int firstYear}) => showDatePicker(
    context: context,
    initialDate: current ?? DateTime(DateTime.now().year - (firstYear < 1990 ? 30 : 0)),
    firstDate: DateTime(firstYear),
    lastDate: DateTime.now(),
  );

  String _teamName(String key) =>
      widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ??
      (key == 'supervisors' ? 'چاودێران' : key);

  String _shiftName(String key) => widget.shifts.where((s) => s.key == key).map((s) => s.name).firstOrNull ?? key;

  @override
  Widget build(BuildContext context) {
    final w = _w;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final leave = await showDialog<bool>(
            context: context,
            builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: AttAlert(
                title: const Text('پاشەکەوت نەکراوە'),
                content: const Text('گۆڕانکارییەکان پاشەکەوت نەکراون. بڕۆیت؟'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('مانەوە')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ڕۆیشتن')),
                ],
              ),
            ),
          );
          if (leave == true && context.mounted) {
            _dirty = false;
            Navigator.of(context).pop();
          }
        },
        child: Scaffold(
          backgroundColor: _bg,
          appBar: ProBar(
            title: ProBarTitle(switch (_job) {
                'supervisor' => 'پرۆفایلی چاودێر',
                'driver' => 'پرۆفایلی شۆفێر',
                'staff' => 'پرۆفایلی کارمەند',
                _ => 'پرۆفایلی کرێکار',
              }),
            actions: [
              // QR ـی ناسنامە: بۆ مەخزەن و وەرشە (هەمان کۆدی سەر باج)
              if (w != null)
                IconButton(
                  key: const ValueKey('profile-qr'),
                  tooltip: 'QR ـی ناسنامە',
                  icon: const Icon(Icons.qr_code_2_rounded),
                  onPressed: () => showIdentityQr(context, workerId: w.id, name: w.name, sub: w.jobName),
                ),
            ],
          ),
          // شریتی پاشەکەوتکردن لە خوارەوە (ناوەڕۆک داناپۆشێت)
          bottomNavigationBar: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _admin && _dirty ? _saveBar() : const SizedBox(width: double.infinity),
          ),
          body: WideBody(maxWidth: 980, child: _error
              ? attErrorView('نەتوانرا بار بکرێت', _load)
              : w == null
              ? const Center(child: CircularProgressIndicator())
              : Stack(children: [_body(w), if (_saving) const LinearProgressIndicator()])),
        ),
      ),
    );
  }

  Widget _body(AttWorker w) {
    final jobIcon = switch (_job) {
      'driver' => Icons.local_shipping_rounded,
      'supervisor' => Icons.badge_rounded,
      'staff' => Icons.business_center_rounded,
      _ => Icons.cleaning_services_rounded,
    };
    final tabs = [
      (Icons.work_rounded, 'کار و مووچە', 0),
      (Icons.badge_rounded, 'زانیاری', 0),
      (Icons.folder_shared_rounded, 'بەڵگەنامە', _docs.length),
      (Icons.key_rounded, 'ئەکاونت و QR', 0),
    ];
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _hero(w, jobIcon)),
        if (_admin)
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabsHeader(
              color: _bg,
              extent: 88 + (MediaQuery.textScalerOf(context).scale(AppText.xs) * 1.6 - 18).clamp(0, 40).toDouble(),
              child: _tabBar(tabs),
            ),
          ),
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, _admin ? 4 : 14, 14, 28),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  child: Column(
                    key: ValueKey(_admin ? _tab : -1),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_admin) ...[
                        // ── کار ──
                        _section('کار', Icons.work_rounded, [
                          if (_admin) ...[
                            // ChoiceChip لەبری SegmentedButton: لە مۆبایلی بچووکیش وشەکان نابڕدرێن
                            Row(
                              children: [
                                for (final (i, (value, label, icon)) in const [
                                  ('worker', 'کرێکار', Icons.cleaning_services_rounded),
                                  ('driver', 'شۆفێر', Icons.local_shipping_rounded),
                                  ('supervisor', 'چاودێر', Icons.badge_rounded),
                                  ('staff', 'ستاف', Icons.business_center_rounded),
                                ].indexed) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: _JobTile(
                                      label: label,
                                      icon: icon,
                                      selected: _job == value,
                                      onTap: () {
                                        setState(() => _job = value);
                                        _changed();
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (_job == 'staff')
                              const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Text(
                                  'ستافی ئیدارە (ژمێریار، فیتەر، پاسەوان...): تەنها لە لیستی مووچەدایە، نەک ئامادەنەبوون و نەخشە.',
                                  style: TextStyle(fontSize: AppText.sm),
                                ),
                              ),
                            const SizedBox(height: 10),
                            _field(_title, 'ناونیشانی کار (بۆ لیستی مووچە)'),
                            if (!_private) _field(_phone, 'ژمارەی مۆبایل', keyboard: TextInputType.phone, ltr: true),
                            _dateRow('ڕۆژی دامەزراندن', _hireDate, (d) => _hireDate = d, firstYear: 1990),
                            if (_job != 'supervisor')
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: Icon(
                                  _hasPhone ? Icons.smartphone_rounded : Icons.phonelink_erase_rounded,
                                  color: _hasPhone ? attGreen : attOrange,
                                ),
                                title: const Text('مۆبایلی زیرەکی هەیە'),
                                subtitle: const Text(
                                  'ئەگەر نەیبێت (بۆ نموونە کرێکاری بەتەمەن)، ئەپ بەکارناهێنێت و چاودێر ئامادەنەبوونی تۆمار دەکات',
                                  style: TextStyle(fontSize: AppText.sm),
                                ),
                                value: _hasPhone,
                                onChanged: (v) {
                                  setState(() => _hasPhone = v);
                                  _changed();
                                },
                              ),
                            if (_job == 'worker')
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: Icon(Icons.public_rounded, color: attBlue),
                                title: const Text('کرێکاری بیانی'),
                                subtitle: const Text(
                                  'لە لیستی مووچەدا لە پەڕەی «ژینگەی بیانی» دادەنرێت',
                                  style: TextStyle(fontSize: AppText.sm),
                                ),
                                value: _foreign,
                                onChanged: (v) {
                                  setState(() => _foreign = v);
                                  _changed();
                                },
                              ),
                          ] else if (!_self)
                            _line('ڕۆژی دامەزراندن', _hireDate == null ? '—' : AttendanceService.dmy(_hireDate!)),
                          const SizedBox(height: 6),
                          for (final s in w.shifts)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                              decoration: BoxDecoration(color: _fill, borderRadius: BorderRadius.circular(AppRadius.lg)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        s.shift == 'evening' ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                                        size: 20,
                                        color: s.shift == 'evening' ? attBlue : attOrange,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(_shiftName(s.shift), style: const TextStyle(fontWeight: FontWeight.w800)),
                                      ),
                                      Text(
                                        _admin ? s.label : (widget.shiftHours[s.shift] ?? '✓'),
                                        style: TextStyle(fontWeight: FontWeight.w900, color: attGreen, fontSize: AppText.lg),
                                      ),
                                    ],
                                  ),
                                  if (_admin && widget.teams.length > 1)
                                    Row(
                                      children: [
                                        Icon(Icons.groups_rounded, size: 18, color: AppColors.muted),
                                        const SizedBox(width: 8),
                                        Text('تیم:', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: DropdownButtonHideUnderline(
                                            child: DropdownButton<String?>(
                                              isExpanded: true,
                                              value: s.team == w.team ? null : s.team,
                                              items: [
                                                DropdownMenuItem(
                                                  value: null,
                                                  child: Text('هەمان تیم (${_teamName(w.team)})'),
                                                ),
                                                for (final t in widget.teams)
                                                  if (t.key != w.team) DropdownMenuItem(value: t.key, child: Text(t.name)),
                                              ],
                                              onChanged: (v) => _setShiftTeam(s.shift, v),
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    const SizedBox(height: 4),
                                ],
                              ),
                            ),
                          if (w.shifts.isEmpty) const Text('هیچ شەفتێکی نییە'),
                          // ڕۆژژمێر لە سەرپەڕەدایە («ئامادەبوون»)؛ لێرە دووبارە ناکرێتەوە
                          if (_admin) _action(Icons.edit_rounded, 'گۆڕینی ناو، شەفت و مووچە', _editShifts, color: attBlue),
                        ]),
                        // ── کرێکار خۆی: ناو و مۆبایل لە سەرەوەن، لێرە تەنها ڕۆژی لەدایکبوون ──
                        if (_self && _birthDate != null)
                          _section('زانیاری کەسی', Icons.badge_rounded, [
                            _line('ڕۆژی لەدایکبوون', AttendanceService.dmy(_birthDate!)),
                          ]),
                      ] else if (_tab == 0) ...[
                        // ── کار ──
                        _section('کار', Icons.work_rounded, [
                          if (_admin) ...[
                            // ChoiceChip لەبری SegmentedButton: لە مۆبایلی بچووکیش وشەکان نابڕدرێن
                            Row(
                              children: [
                                for (final (i, (value, label, icon)) in const [
                                  ('worker', 'کرێکار', Icons.cleaning_services_rounded),
                                  ('driver', 'شۆفێر', Icons.local_shipping_rounded),
                                  ('supervisor', 'چاودێر', Icons.badge_rounded),
                                  ('staff', 'ستاف', Icons.business_center_rounded),
                                ].indexed) ...[
                                  if (i > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: _JobTile(
                                      label: label,
                                      icon: icon,
                                      selected: _job == value,
                                      onTap: () {
                                        setState(() => _job = value);
                                        _changed();
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (_job == 'staff')
                              const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Text(
                                  'ستافی ئیدارە (ژمێریار، فیتەر، پاسەوان...): تەنها لە لیستی مووچەدایە، نەک ئامادەنەبوون و نەخشە.',
                                  style: TextStyle(fontSize: AppText.sm),
                                ),
                              ),
                            const SizedBox(height: 10),
                            _field(_title, 'ناونیشانی کار (بۆ لیستی مووچە)'),
                            if (!_private) _field(_phone, 'ژمارەی مۆبایل', keyboard: TextInputType.phone, ltr: true),
                            _dateRow('ڕۆژی دامەزراندن', _hireDate, (d) => _hireDate = d, firstYear: 1990),
                            if (_job != 'supervisor')
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: Icon(
                                  _hasPhone ? Icons.smartphone_rounded : Icons.phonelink_erase_rounded,
                                  color: _hasPhone ? attGreen : attOrange,
                                ),
                                title: const Text('مۆبایلی زیرەکی هەیە'),
                                subtitle: const Text(
                                  'ئەگەر نەیبێت (بۆ نموونە کرێکاری بەتەمەن)، ئەپ بەکارناهێنێت و چاودێر ئامادەنەبوونی تۆمار دەکات',
                                  style: TextStyle(fontSize: AppText.sm),
                                ),
                                value: _hasPhone,
                                onChanged: (v) {
                                  setState(() => _hasPhone = v);
                                  _changed();
                                },
                              ),
                            if (_job == 'worker')
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                secondary: Icon(Icons.public_rounded, color: attBlue),
                                title: const Text('کرێکاری بیانی'),
                                subtitle: const Text(
                                  'لە لیستی مووچەدا لە پەڕەی «ژینگەی بیانی» دادەنرێت',
                                  style: TextStyle(fontSize: AppText.sm),
                                ),
                                value: _foreign,
                                onChanged: (v) {
                                  setState(() => _foreign = v);
                                  _changed();
                                },
                              ),
                          ] else if (!_self)
                            _line('ڕۆژی دامەزراندن', _hireDate == null ? '—' : AttendanceService.dmy(_hireDate!)),
                          const SizedBox(height: 6),
                          for (final s in w.shifts)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                              decoration: BoxDecoration(color: _fill, borderRadius: BorderRadius.circular(AppRadius.lg)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        s.shift == 'evening' ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                                        size: 20,
                                        color: s.shift == 'evening' ? attBlue : attOrange,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(_shiftName(s.shift), style: const TextStyle(fontWeight: FontWeight.w800)),
                                      ),
                                      Text(
                                        _admin ? s.label : (widget.shiftHours[s.shift] ?? '✓'),
                                        style: TextStyle(fontWeight: FontWeight.w900, color: attGreen, fontSize: AppText.lg),
                                      ),
                                    ],
                                  ),
                                  if (_admin && widget.teams.length > 1)
                                    Row(
                                      children: [
                                        Icon(Icons.groups_rounded, size: 18, color: AppColors.muted),
                                        const SizedBox(width: 8),
                                        Text('تیم:', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: DropdownButtonHideUnderline(
                                            child: DropdownButton<String?>(
                                              isExpanded: true,
                                              value: s.team == w.team ? null : s.team,
                                              items: [
                                                DropdownMenuItem(
                                                  value: null,
                                                  child: Text('هەمان تیم (${_teamName(w.team)})'),
                                                ),
                                                for (final t in widget.teams)
                                                  if (t.key != w.team) DropdownMenuItem(value: t.key, child: Text(t.name)),
                                              ],
                                              onChanged: (v) => _setShiftTeam(s.shift, v),
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    const SizedBox(height: 4),
                                ],
                              ),
                            ),
                          if (w.shifts.isEmpty) const Text('هیچ شەفتێکی نییە'),
                          // ڕۆژژمێر لە سەرپەڕەدایە («ئامادەبوون»)؛ لێرە دووبارە ناکرێتەوە
                          if (_admin) _action(Icons.edit_rounded, 'گۆڕینی ناو، شەفت و مووچە', _editShifts, color: attBlue),
                        ]),
                        // ── مووچە (تەنها سەرپەرشتیار) ──
                        if (_admin)
                          _section('مووچە', Icons.payments_rounded, [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: DropdownButtonFormField<String>(
                                initialValue: _payMode,
                                isExpanded: true,
                                decoration: _deco('شێوەی مووچە', Icons.payments_rounded),
                                items: [
                                  for (final e in payModes.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                                ],
                                onChanged: (v) {
                                  setState(() => _payMode = v ?? 'attendance');
                                  _changed();
                                },
                              ),
                            ),
                            _field(_food, 'دەرماڵەی خواردنی مانگانە (دینار)', keyboard: TextInputType.number, input: wholeInput, ltr: true),
                            _field(_group, 'پەڕەی تایبەتی مووچە (بەتاڵ = ئاسایی)'),
                          ]),
                        if (_admin && (widget.loader == null || SamePerson.loader != null)) SamePersonCard(worker: w),
                        if (_admin && (widget.loader == null || widget.payLoader != null))
                          PayHistoryCard(workerId: widget.workerId, shifts: widget.shifts, loader: widget.payLoader),
                      ] else if (_tab == 1) ...[
                          // ── زانیاری کەسی ──
                          _section('زانیاری کەسی', Icons.badge_rounded, [
                            if (_admin) ...[
                              _field(_phone, 'ژمارەی مۆبایل', keyboard: TextInputType.phone, ltr: true),
                              _field(_nationalId, 'ژمارەی کارتی نیشتمانی', keyboard: TextInputType.number, ltr: true),
                              _dateRow('ڕۆژی لەدایکبوون', _birthDate, (d) => _birthDate = d, firstYear: 1940),
                              _field(_address, 'ناونیشان (گەڕەک، شەقام)'),
                              _field(_emName, 'کەسی پەیوەندی بۆ کاتی پێویست'),
                              _field(_emPhone, 'ژمارەی کەسی پەیوەندی', keyboard: TextInputType.phone, ltr: true),
                            ] else ...[
                              // خانە بەتاڵەکان پیشان نادرێن
                              if (_nationalId.text.isNotEmpty) _line('ژمارەی کارتی نیشتمانی', _nationalId.text),
                              if (_birthDate != null) _line('ڕۆژی لەدایکبوون', AttendanceService.dmy(_birthDate!)),
                              if (_address.text.isNotEmpty) _line('ناونیشان', _address.text),
                              if (_emName.text.isNotEmpty || _emPhone.text.isNotEmpty)
                                _line('کەسی پەیوەندی', [_emName.text, _emPhone.text].where((x) => x.isNotEmpty).join(' — ')),
                              if (_nationalId.text.isEmpty &&
                                  _birthDate == null &&
                                  _address.text.isEmpty &&
                                  _emName.text.isEmpty)
                                const Text('هێشتا تۆمار نەکراوە — ئەگەر پێویستە، بە چاودێرەکەت بڵێ'),
                            ],
                          ]),
                          // ── خانەی زیادە (تێبینی سەرپەرشتیار — کرێکار نایبینێت) ──
                          if (!_self)
                            _section('زانیاری زیاتر', Icons.playlist_add_rounded, [
                              if (_extra.isEmpty)
                                Text(_admin ? 'بۆ نموونە: جۆری خوێن، قەبارەی جلوبەرگ، ژمارەی حساب...' : '—'),
                              for (final (i, (l, v)) in _extra.indexed)
                                _admin
                                    ? Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: Row(
                                          children: [
                                            Expanded(flex: 2, child: _miniField(l, 'ناونیشان')),
                                            const SizedBox(width: 6),
                                            Expanded(flex: 3, child: _miniField(v, 'زانیاری')),
                                            IconButton(tooltip: 'کەمکردنەوە', 
                                              onPressed: () {
                                                setState(() => _extra.removeAt(i));
                                                _changed();
                                              },
                                              icon: Icon(Icons.remove_circle_outline_rounded, color: attRed),
                                            ),
                                          ],
                                        ),
                                      )
                                    : _line(l.text, v.text),
                              if (_admin)
                                _action(Icons.add_rounded, 'خانەیەکی نوێ', () {
                                  setState(() => _extra.add((TextEditingController(), TextEditingController())));
                                  _changed();
                                }),
                            ]),
                        if (_w != null) _equipmentSection(),
                      ] else if (_tab == 2) ...[
                          // ── بەڵگەنامەکان (تەنها سەرپەرشتیار) ──
                          if (!_self)
                            _section('بەڵگەنامەکان', Icons.folder_shared_rounded, [
                              if (_admin) _docActions(),
                              if (_docs.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Text(
                                      _admin ? 'وێنەی کارتی نیشتمانی و بەڵگەنامەکانی تر زیاد بکە، هی خۆی و خێزانەکەشی' : '—',
                                      style: TextStyle(color: AppColors.muted)),
                                ),
                              for (final (owner, docs) in _docOwners()) ...[
                                if (owner.relation.isNotEmpty || _docOwners().length > 1)
                                  Container(
                                    margin: const EdgeInsets.only(top: 6, bottom: 8),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: attGreen.withValues(alpha: .08),
                                      borderRadius: BorderRadius.circular(AppRadius.md),
                                    ),
                                    child: Row(children: [
                                      Icon(owner.relation.isEmpty ? Icons.person_rounded : Icons.family_restroom_rounded,
                                          size: 18, color: attGreen),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(owner.ownerLabel,
                                            style: TextStyle(fontWeight: FontWeight.w900, color: attGreen, fontSize: AppText.md)),
                                      ),
                                      Text('${docs.length}',
                                          style: TextStyle(fontWeight: FontWeight.w800, color: attGreen, fontSize: AppText.sm)),
                                    ]),
                                  ),
                                LayoutBuilder(builder: (context, c) {
                                  final cols = c.maxWidth >= 900 ? 3 : c.maxWidth >= 600 ? 2 : 1;
                                  final w = (c.maxWidth - 10 * (cols - 1)) / cols;
                                  final groups = _docGroups(docs);
                                  return Wrap(spacing: 10, runSpacing: 10, children: [
                                    for (final g in groups.$1)
                                      SizedBox(
                                        width: w,
                                        child: _DocPairTile(
                                            name: g.$1, front: g.$2, back: g.$3,
                                            onDelete: _admin ? () => _deleteDocument([?g.$2, ?g.$3]) : null,
                                            onExpiry: _admin ? () => _setExpiry([?g.$2, ?g.$3]) : null),
                                      ),
                                    for (final d in groups.$2)
                                      SizedBox(
                                        width: w,
                                        child: _DocPairTile(
                                            name: d.title, front: d, single: true,
                                            onDelete: _admin ? () => _deleteDocument([d]) : null,
                                            onExpiry: _admin ? () => _setExpiry([d]) : null),
                                      ),
                                  ]);
                                }),
                                const SizedBox(height: 4),
                              ],
                            ]),
                      ] else ...[
                        // ── ئەکاونتی ئەپ (تەنها سەرپەرشتیار) ──
                        if (_admin && _accountLoaded) _accountSection(w),
                        // ── QR ـی ناسنامە: بۆ کەرەستەی مەخزەن و مووچە (گاز و وەرشە: QR ـی ئۆتۆمبێل) ──
                        if (_admin)
                          _section('QR ـی ناسنامە (کەرەستە و مووچە)', Icons.qr_code_2_rounded, [
                            Text(
                              'هەر کارمەندێک QR ـێکی ناسنامەی هەیە: لە ئەکاونتی خۆیدا و لەسەر باجەکەی. '
                              'تەنها بۆ کەرەستەی مەخزەن و وەرگرتنی مووچەیە. '
                              'گاز و وەرشە QR ـی ئۆتۆمبێلەکەیان دەوێت، کە لای شۆفێرەکەیەتی. بۆ چوونەژوورەوەش نییە.',
                              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5),
                            ),
                            const SizedBox(height: 8),
                            IdentityQrTile(workerId: w.id, name: w.name, sub: w.jobName),
                            const SizedBox(height: 8),
                            _action(Icons.badge_rounded, 'باجی کرێکار (PDF)', _saving ? null : _printBadge),
                          ]),
                        // ── وێنەی سەرەکی ──
                        if (_admin && !w.isSupervisor && w.hasPhone)
                          _section('وێنەی سەرەکی (بۆ بەراورد)', Icons.face_retouching_natural_rounded, [
                            Row(
                              children: [
                                if (!_self) ...[
                                  DocImage(path: w.faceRef, radius: 34, title: w.name),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(
                                  child: Text(switch (w.faceStatus) {
                                    'approved' => '✅ پەسەندکراوە',
                                    'pending' => '⏳ چاوەڕێی پەسەندکردن',
                                    'rejected' =>
                                      _self
                                          ? '❌ ڕەتکراوەتەوە؛ دەبێت دووبارە وێنە بگریت'
                                          : '❌ ڕەتکراوەتەوە؛ کرێکار دەبێت دووبارە وێنە بگرێت',
                                    _ => 'هێشتا وێنەی نەگرتووە (لە ئەپەکەی خۆیدا داوای لێ دەکرێت)',
                                  }, style: const TextStyle(fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                            if (_admin && w.faceStatus != 'none')
                              _action(Icons.restart_alt_rounded, 'داوای وێنەی نوێ بکە', () async {
                                final r = await AttendanceService.resetFaceRef(w.id);
                                AdminAlerts.recount();
                                if (!mounted) return;
                                attSnack(
                                  context,
                                  r == 'ok' ? 'کرێکار دەبێت وێنەیەکی نوێ بگرێت' : 'کارەکە نەکرا. کەمێکی تر دووبارە هەوڵ بدە.',
                                  ok: r == 'ok',
                                );
                                _load();
                              }, color: attOrange),
                          ]),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// سەرپەڕەی بچووک: وێنە لە لایەک، ناو و زانیاری لە لایەکی تر؛ کردارە خێراکان لە خوارەوە
  Widget _hero(AttWorker w, IconData jobIcon) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [_deep, Color(0xFF15553E)],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        // بازنەی ڕووناکی نەرم بۆ قووڵی
        PositionedDirectional(
          top: -70,
          start: -50,
          child: Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .05)),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [Color(0xFFE9C46A), Color(0xFFB8893B)]),
                              boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 5))],
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.surface),
                              child: DocImage(path: w.photo, radius: 38, title: w.name),
                            ),
                          ),
                          if (_admin)
                            PositionedDirectional(
                              bottom: -2,
                              end: -2,
                              // ناوچەی دەست‌لێدان ٤٨×٤٨، بازنەی بینراو بچووک لە گۆشەکەدا
                              child: Tooltip(
                                message: 'گۆڕینی وێنە',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _saving ? null : _changePhoto,
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Align(
                                      alignment: AlignmentDirectional.bottomEnd,
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: attOrange,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2.5),
                                        ),
                                        child: const Icon(Icons.photo_camera_rounded, size: 14, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: AppText.h2,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                height: 1.25,
                              ),
                            ),
                            if (_title.text.trim().isNotEmpty)
                              Text(
                                _title.text.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFFE9C46A),
                                  fontSize: AppText.sm,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _heroChip(jobNames[_job] ?? 'کرێکار', jobIcon),
                                if (widget.teams.isNotEmpty) _heroChip(staffPlace(w, _teamName), Icons.groups_rounded),
                                if (!w.active) _heroChip('لابراوە', Icons.block_rounded, color: const Color(0xFFFFCDD2)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // کردارە خێراکان: شریتێکی شووشەیی
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: Colors.white.withValues(alpha: .12)),
                    ),
                    child: _quickGrid(context, [
                        if (w.phone.isNotEmpty)
                          _quick(
                            Icons.call_rounded,
                            w.phone,
                            () => launchUrl(Uri(scheme: 'tel', path: w.phone.replaceAll(RegExp(r'[^\d+]'), ''))),
                            ltr: true,
                          ),
                        if (w.shifts.isNotEmpty) _quick(Icons.calendar_month_rounded, 'ئامادەبوون', () => _openMonth(w)),
                        if (_admin)
                          _quick(
                            Icons.history_rounded,
                            'گۆڕانکاری',
                            () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => AuditScreen(workerId: w.id, title: 'گۆڕانکارییەکان — ${w.name}'),
                              ),
                            ),
                          ),
                        if (_admin) _quick(Icons.tune_rounded, 'مووچە', _editShifts),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// تابەکانی پرۆفایل (تەنها سەرپەرشتیار): لە سەرەوە دەمێننەوە کاتی سکرۆڵ
  Widget _tabBar(List<(IconData, String, int)> tabs) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: const [BoxShadow(color: Color(0x140B3D24), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: Row(
          children: [
            for (final (i, (icon, label, n)) in tabs.indexed)
              Expanded(
                child: Semantics(
                  selected: _tab == i,
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    onTap: () => setState(() => _tab = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: _tab == i ? _deep : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Badge(
                            isLabelVisible: n > 0,
                            label: Text('$n'),
                            backgroundColor: AppColors.fill(attOrange),
                            child: Icon(icon, size: 20, color: _tab == i ? Colors.white : AppColors.muted),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: AppText.xs,
                                fontWeight: FontWeight.w800,
                                color: _tab == i ? Colors.white : AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  static Color get _bg => AppColors.paper;
  static const _deep = Color(0xFF0B3326);
  static Color get _fill => AppColors.wash;

  void _openMonth(AttWorker w) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => WorkerMonthScreen(
        workerId: w.id,
        name: w.name,
        teamName: widget.teams.isEmpty ? '' : staffPlace(w, _teamName),
        shifts: widget.shifts,
      ),
    ),
  );

  Widget _saveBar() => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      boxShadow: [BoxShadow(color: Color(0x1A0B3D24), blurRadius: 20, offset: Offset(0, -4))],
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            Icon(Icons.edit_note_rounded, color: attOrange),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('گۆڕانکاری پاشەکەوت نەکراوە', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.fill(attGreen),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
              ),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded),
              label: const Text('پاشەکەوتکردن', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _heroChip(String text, IconData icon, {Color color = Colors.white}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: Colors.white24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm),
        ),
      ],
    ),
  );

  /// کردارە خێراکان: لە دەقی گەورەدا دوو لە هەر دێڕێک، ئەگینا هەموو لە یەک دێڕ
  Widget _quickGrid(BuildContext context, List<Widget> items) {
    if (MediaQuery.textScalerOf(context).scale(1) <= 1.3 || items.length < 3) return Row(children: items);
    return Column(children: [
      for (var i = 0; i < items.length; i += 2)
        Row(children: [items[i], if (i + 1 < items.length) items[i + 1] else const Spacer()]),
    ]);
  }

  Widget _quick(IconData icon, String label, VoidCallback onTap, {bool ltr = false}) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(icon, color: attGreen, size: 20),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textDirection: ltr ? TextDirection.ltr : null,
                style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// 📎 سێ کرداری بەڵگەنامە: نوێ، PDF، باج
  Widget _docActions() {
    Widget tile(String key, IconData icon, String label, String sub, Color c, VoidCallback? onTap) => Expanded(
          child: Material(
            key: ValueKey('doc-action-$key'),
            color: c.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                child: Column(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppColors.fill(c), borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Icon(icon, color: Colors.white, size: 21),
                  ),
                  const SizedBox(height: 6),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: c)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        tile('new', Icons.add_photo_alternate_rounded, 'بەڵگەنامەی نوێ', 'وێنە بگرە', attGreen,
            _saving ? null : _addDocument),
        const SizedBox(width: 8),
        tile('pdf', Icons.print_rounded, 'PDF بۆ چاپ', 'هەڵبژاردن • A4', attBlue,
            _saving || _docs.isEmpty ? null : _printDocuments),
        const SizedBox(width: 8),
        tile('badge', Icons.badge_rounded, 'باجی کرێکار', 'PDF', attOrange, _saving ? null : _printBadge),
      ]),
    );
  }

  /// کرداری لاوەکی لە ناو بەشێک (دوگمەی نەرم)
  Widget _action(IconData icon, String label, VoidCallback? onTap, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: color ?? attGreen,
          backgroundColor: (color ?? attGreen).withValues(alpha: .08),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    ),
  );

  /// ئەکاونت: دروستکردن، پاسۆردی نوێ، کارتی چاپکراو
  Widget _accountSection(AttWorker w) {
    final acc = _account;
    final noPhone = !w.hasPhone && w.job != 'supervisor';
    return _section('ئەکاونتی ئەپ (چوونەژوورەوە)', Icons.key_rounded, [
      if (acc != null) ...[
        _line('چوونەژوورەوە بە', '${acc['login'] ?? ''}'),
        _line('ڕۆڵ', acc['role'] == 'supervisor' ? 'چاودێر' : (acc['role'] == 'admin' ? 'سەرپەرشتیار' : 'کرێکار')),
        _line('مۆبایل', acc['device_bound'] == true ? 'بەستراوە بە مۆبایلەکەیەوە' : 'هێشتا نەچووەتە ژوورەوە'),
        if (acc['role'] == 'worker')
          _line('QR', acc['qr_at'] == null ? 'نییە' : 'هەیە (${AttendanceService.dmy(DateTime.parse('${acc['qr_at']}').toLocal())})'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (acc['role'] == 'worker' && w.active)
            _action(Icons.qr_code_2_rounded, 'کارتی QR ـی نوێ', _saving ? null : () => _newQrCard(w)),
          // پاسۆردی سەرپەرشتیار لێرەوە ناگۆڕدرێت (سێرڤەریش ڕەتی دەکاتەوە)
          if (acc['role'] != 'admin')
            _action(Icons.password_rounded, 'پاسۆردی نوێ', _saving ? null : () => _newPassword(w), color: attOrange),
          if (acc['qr_at'] != null)
            _action(Icons.qr_code_rounded, 'هەڵوەشاندنەوەی QR', _saving ? null : () => _revokeQr(w), color: attRed),
        ]),
      ] else ...[
        Text(
          noPhone
              ? 'لە پرۆفایلەکەیدا «مۆبایلی زیرەکی نییە» دیاری کراوە. ئەگەر ئێستا مۆبایلی هەیە، سەرەتا ئەوە بگۆڕە.'
              : 'هێشتا ئەکاونتی نییە. بە ژمارەی مۆبایلەکەی (${w.phone.isEmpty ? '—' : w.phone}) ئەکاونتێکی بۆ دروست دەکرێت، '
                  'و پاسۆردێکی 6 ژمارەیی وەردەگریت بۆ چاپکردن.',
          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
        ),
        if (!noPhone) _action(Icons.person_add_alt_1_rounded, 'دروستکردنی ئەکاونت', _saving ? null : () => _createAccount(w)),
      ],
    ]);
  }

  Future<void> _createAccount(AttWorker w) async {
    if (_dirty) {
      attSnack(context, 'سەرەتا گۆڕانکارییەکان پاشەکەوت بکە (ژمارەی مۆبایل)', ok: false);
      return;
    }
    setState(() => _saving = true);
    try {
      final a = await AccountService.createOne(w.id);
      if (!mounted) return;
      switch (a.status) {
        case 'created':
          await _showCard((await AccountService.withQr([a])).first);
        case 'linked':
          attSnack(context, 'ئەکاونتێکی پێشووی هەبوو؛ پێکەوە بەستران ✅');
        case 'exists':
          attSnack(context, 'پێشتر ئەکاونتی هەیە');
        case 'bad_phone':
          attSnack(context, 'ژمارەی مۆبایلەکەی دروست نییە (دەبێت 07xxxxxxxxx بێت)', ok: false);
        case 'taken':
          attSnack(context, 'ئەم ژمارە مۆبایلە هی کەسێکی ترە؛ ژمارەیەکی تر بنووسە', ok: false);
        default:
          attSnack(context, 'نەتوانرا دروست بکرێت', ok: false);
      }
      _account = await AccountService.accountOf(w.id);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەتوانرا دروست بکرێت'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _revokeQr(AttWorker w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('هەڵوەشاندنەوەی QR'),
          content: Text('QR ی سەر کارتی ${w.name} ئیتر کار ناکات (بۆ نموونە کارتەکە ون بووە). '
              'پاسۆردەکەی وەک خۆی دەمێنێت. بەردەوام بیت؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('هەڵوەشاندنەوە')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await AccountService.revokeQr(w.id);
      _account = await AccountService.accountOf(w.id);
      if (!mounted) return;
      setState(() {});
      attSnack(context, r == 'ok' ? 'QR هەڵوەشایەوە' : 'نەتوانرا', ok: r == 'ok');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەتوانرا'), ok: false);
    }
  }

  /// 🔳 کارتی QR ـی نوێ: دەست لە پاسۆردەکەی نادات
  Future<void> _newQrCard(AttWorker w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('کارتی QR ـی نوێ'),
          content: Text('QR ـی نوێ بۆ ${w.name} دروست دەکرێت و QR ـی کارتە کۆنەکەی یەکسەر کار ناکات. '
              'پاسۆردەکەی وەک خۆی دەمێنێت. بەردەوام بیت؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('دروستکردنی کارت')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final cards = await AccountService.qrCards(workerId: w.id);
      _account = await AccountService.accountOf(w.id);
      if (!mounted) return;
      setState(() {});
      if (cards.isEmpty || cards.first.qr == null) {
        attSnack(context, 'نەتوانرا', ok: false);
        return;
      }
      await _showCard(cards.first);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەتوانرا'), ok: false);
    }
  }

  /// 🔑 پاسۆرد تەنها لێرەوە دەگۆڕێت: یەک کەس، و دوای دووپاتکردنەوەی سەرپەرشتیار
  Future<void> _newPassword(AttWorker w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('گۆڕینی پاسۆرد'),
          content: Text('پاسۆردێکی نوێ بۆ ${w.name} دروست دەکرێت و پاسۆردە کۆنەکەی کار ناکات. '
              'تەنها کاتێک ئەمە بکە کە پاسۆردەکەی لەبیر چووە. بەردەوام بیت؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('گۆڕینی پاسۆرد')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final pass = await AccountService.newPassword(w.id);
      if (!mounted) return;
      if (!RegExp(r'^\d{6}$').hasMatch(pass)) {
        attSnack(context, 'نەتوانرا', ok: false);
        return;
      }
      await _showCard(CreatedAccount(
          workerId: w.id, name: w.name, phone: '${_account?['login'] ?? w.phone}', team: w.team, password: pass, status: 'created'));
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەتوانرا'), ok: false);
    }
  }

  /// ژمارە (و پاسۆرد، ئەگەر نوێ بێت) بە گەورەیی، لەگەڵ کارتی PDF و کۆپی
  Future<void> _showCard(CreatedAccount a) => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            title: Text('ئەکاونتی ${a.name}'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                  switch ((a.qr, a.password)) {
                    (null, _) => 'ئەمانە بدە بە کەسەکە. پاسۆردەکە تەنها ئێستا دەردەکەوێت.',
                    (_, null) => 'کارتی PDF چاپ بکە و بیدە بە کەسەکە: QR ـەکە تەنها ئێستا دەردەکەوێت. پاسۆردەکەی نەگۆڕاوە.',
                    _ => 'کارتی PDF چاپ بکە و بیدە بە کەسەکە: QR و پاسۆرد تەنها ئێستا دەردەکەون.',
                  },
                  style: const TextStyle(fontSize: AppText.sm)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: _fill, borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Column(children: [
                  Text('ژمارەی مۆبایل', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                  SelectableText(a.phone,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  if (a.password != null) ...[
                    const SizedBox(height: 8),
                    Text('پاسۆرد', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                    SelectableText(a.password!,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: attGreen, letterSpacing: 4)),
                  ],
                ]),
              ),
            ]),
            actions: [
              if (a.password != null)
                TextButton.icon(
                  onPressed: () => Clipboard.setData(ClipboardData(text: 'ژمارە: ${a.phone}\nپاسۆرد: ${a.password}')),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('کۆپی'),
                ),
              TextButton.icon(
                onPressed: () async {
                  try {
                    await AccountService.shareCard(a, _teamName(a.team));
                  } catch (e) {
                    if (ctx.mounted) attSnack(ctx, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
                  }
                },
                icon: const Icon(Icons.picture_as_pdf_rounded),
                label: const Text('کارتی PDF'),
              ),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('تەواو')),
            ],
          ),
        ),
      );

  // ── 👕 جل و ئامێر ──────────────────────────────────────────────────
  Widget _equipmentSection() {
    final out = _equip.where((e) => !e.returned).toList();
    final back = _equip.where((e) => e.returned).toList();
    String d(DateTime x) => AttendanceService.dmy(x);
    Widget row(Equipment e) => Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          decoration: BoxDecoration(color: _fill, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Row(children: [
            Icon(e.returned ? Icons.assignment_return_rounded : Icons.checkroom_rounded,
                size: 20, color: e.returned ? AppColors.muted : attGreen),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${e.item}${e.qty > 1 ? ' × ${e.qty}' : ''}',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        decoration: e.returned ? TextDecoration.lineThrough : null,
                        color: e.returned ? AppColors.muted : null)),
                Text(
                    'دراوە ${d(e.givenOn)}${e.returned ? ' • گەڕاوەتەوە ${d(e.returnedOn!)}' : ''}'
                    '${e.note.isEmpty ? '' : ' • ${e.note}'}',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
            PopupMenuButton<String>(
              tooltip: 'زیاتر',
              onSelected: (v) => _equipAction(e, v),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'return', child: Text(e.returned ? 'هێشتا لای کرێکارە' : 'گەڕایەوە')),
                const PopupMenuItem(value: 'delete', child: Text('سڕینەوە')),
              ],
            ),
          ]),
        );
    return _section('جل و ئامێر', Icons.checkroom_rounded, [
      if (_equip.isEmpty)
        Text('هیچ شتێک تۆمار نەکراوە. جلی کار، پێڵاو، دەستکێش، گسک… ئەوەی دەدرێت بە کرێکار لێرە بنووسە.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
      if (out.isNotEmpty) ...[
        Text('لای کرێکارە (${out.length})', style: TextStyle(fontWeight: FontWeight.w900, color: attGreen)),
        const SizedBox(height: 6),
        for (final e in out) row(e),
      ],
      if (back.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text('گەڕاوەتەوە (${back.length})', style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.muted)),
        const SizedBox(height: 6),
        for (final e in back) row(e),
      ],
      _action(Icons.add_rounded, 'زیادکردن', _saving ? null : _addEquipment),
    ]);
  }

  Future<void> _reloadEquipment() async {
    final l = await Equipment.list(widget.workerId);
    if (mounted) setState(() => _equip = l);
  }

  Future<void> _equipAction(Equipment e, String v) async {
    try {
      if (v == 'return') {
        await Equipment.setReturned(e.id, e.returned ? null : DateTime.now());
      } else if (v == 'delete') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => Directionality(
            textDirection: TextDirection.rtl,
            child: AttAlert(
              title: Text('سڕینەوەی «${e.item}»؟'),
              content: const Text('تەنها ئەگەر بە هەڵە تۆمار کرابێت. ئەگەر گەڕاوەتەوە، «گەڕایەوە» هەڵبژێرە.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('سڕینەوە'),
                ),
              ],
            ),
          ),
        );
        if (ok != true) return;
        await Equipment.delete(e.id);
      }
      await _reloadEquipment();
    } catch (err) {
      if (mounted) attSnack(context, friendlyError(err), ok: false);
    }
  }

  Future<void> _addEquipment() async {
    final item = TextEditingController(), note = TextEditingController();
    var qty = 1;
    var on = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            title: const Text('جل یان ئامێر'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final x in Equipment.common)
                    ChoiceChip(
                      label: Text(x),
                      selected: item.text == x,
                      onSelected: (_) => set(() => item.text = x),
                    ),
                ]),
                const SizedBox(height: 10),
                TextField(
                  controller: item,
                  maxLength: 80,
                  onChanged: (_) => set(() {}),
                  decoration: const InputDecoration(labelText: 'ناو', counterText: ''),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  const Text('ژمارە'),
                  const Spacer(),
                  IconButton(tooltip: 'کەمکردنەوە', 
                      onPressed: qty <= 1 ? null : () => set(() => qty--),
                      icon: const Icon(Icons.remove_circle_outline_rounded)),
                  Text('$qty', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  IconButton(tooltip: 'زیادکردن', 
                      onPressed: qty >= 100 ? null : () => set(() => qty++),
                      icon: const Icon(Icons.add_circle_outline_rounded)),
                ]),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_rounded),
                  label: Text('ڕێکەوت: ${AttendanceService.dmy(on)}'),
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: c, initialDate: on, firstDate: DateTime(2020), lastDate: DateTime.now());
                    if (d != null) set(() => on = d);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: note,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'تێبینی (قەبارە، ڕەنگ…)', counterText: ''),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(
                  onPressed: item.text.trim().isEmpty ? null : () => Navigator.pop(c, true), child: const Text('تۆمارکردن')),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await Equipment.add(widget.workerId, item.text, qty: qty, givenOn: on, note: note.text);
      await _reloadEquipment();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    }
  }

  // ── 🪪 باجی کرێکار ─────────────────────────────────────────────────
  Future<void> _printBadge() async {
    final w = _w;
    if (w == null) return;
    setState(() => _saving = true);
    try {
      Uint8List? photo;
      if (w.photo != null) {
        try {
          photo = await AttendanceService.docBytes(w.photo!);
        } catch (_) {}
      }
      if (photo == null && mounted) {
        attSnack(context, 'وێنەی پرۆفایلی نییە؛ باجەکە بێ وێنە دروست دەکرێت', ok: false);
      }
      final pdf = await BadgePdf.build([
        BadgeData(id: w.id, name: w.name, job: w.jobName, team: staffPlace(w, _teamName), photo: photo),
      ]);
      await exportFile(pdf, 'باج_${w.name}.pdf', mime: 'application/pdf', subject: 'باجی ${w.name}');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── ⏰ کاتی بەسەرچوونی بەڵگەنامە ─────────────────────────────────────
  Future<void> _setExpiry(List<WorkerDocument> ds) async {
    final cur = ds.map((d) => d.expiresOn).whereType<DateTime>().firstOrNull;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'کەی بەسەردەچێت؟',
      initialDate: cur ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
    );
    if (picked == null && cur == null) return;
    if (!mounted) return;
    var value = picked;
    if (picked == null) {
      // پاشگەزبوونەوە لە کاتێکدا بەروارێک هەیە ← پرسیار: لابردن؟
      final rm = await showDialog<bool>(
        context: context,
        builder: (c) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            title: const Text('کاتی بەسەرچوون لاببرێت؟'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('لابردن')),
            ],
          ),
        ),
      );
      if (rm != true) return;
      value = null;
    }
    try {
      await ExpiringDoc.setExpiry([for (final d in ds) d.id], value);
      final docs = await AttendanceService.documents(widget.workerId);
      if (mounted) setState(() => _docs = docs);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      boxShadow: const [BoxShadow(color: Color(0x0F0B3D24), blurRadius: 16, offset: Offset(0, 4))],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: attGreen.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: attGreen, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );

  InputDecoration _deco(String label, IconData? icon) => InputDecoration(
    labelText: label,
    prefixIcon: icon == null ? null : Icon(icon, size: 20, color: AppColors.muted),
    filled: true,
    fillColor: _fill,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    // پڕکراوە بە لەیبڵی ناوەوە (نەک لەسەر هێڵی دەوروبەر)
    border: UnderlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
    enabledBorder: UnderlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
    focusedBorder: UnderlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      borderSide: BorderSide(color: attGreen, width: 2),
    ),
  );

  Widget _field(TextEditingController c, String label,
          {TextInputType? keyboard, List<TextInputFormatter>? input, bool ltr = false, IconData? icon}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          inputFormatters: input ?? (keyboard == null ? null : const [LatinDigitsFormatter()]),
          textDirection: ltr ? TextDirection.ltr : null,
          onChanged: (_) => _changed(),
          decoration: _deco(label, icon ?? _iconFor(label)),
        ),
      );

  /// ئایکۆنی خانە بە پێی ناوەکەی
  IconData? _iconFor(String label) {
    if (label.contains('مۆبایل') || label.contains('ژمارەی کەسی')) return Icons.phone_rounded;
    if (label.contains('کارتی نیشتمانی')) return Icons.credit_card_rounded;
    if (label.contains('ناونیشانی کار')) return Icons.work_outline_rounded;
    if (label.contains('ناونیشان')) return Icons.location_on_outlined;
    if (label.contains('خواردن')) return Icons.restaurant_rounded;
    if (label.contains('پەڕەی تایبەت')) return Icons.description_outlined;
    if (label.contains('کەسی پەیوەندی')) return Icons.contact_emergency_outlined;
    return null;
  }

  Widget _miniField(TextEditingController c, String hint) => TextField(
    controller: c,
    onChanged: (_) => _changed(),
    decoration: _deco(hint, null).copyWith(labelText: null, hintText: hint),
  );

  Widget _dateRow(String label, DateTime? value, void Function(DateTime?) set, {required int firstYear}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: _fill,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () async {
          final d = await _pickDate(value, firstYear: firstYear);
          if (d != null) {
            setState(() => set(d));
            _changed();
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.event_rounded, size: 20, color: AppColors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: TextStyle(color: AppColors.muted)),
              ),
              Text(
                value == null ? 'دیاری بکە' : AttendanceService.dmy(value),
                style: TextStyle(fontWeight: FontWeight.w800, color: value == null ? attGreen : AppColors.ink),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _line(String a, String b) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(a, style: TextStyle(color: Theme.of(context).hintColor)),
        ),
        Expanded(
          flex: 3,
          child: Text(b.isEmpty ? '—' : b, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

/// وێنەی بازنەیی لە worker_docs؛ لەسەری بدە بۆ گەورەکردن
class DocImage extends StatelessWidget {
  const DocImage({super.key, required this.path, this.radius = 22, this.title = ''});

  final String? path;
  final double radius;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = path;
    // بێ وێنە: یەکەم پیتی ناو لەسەر ڕەنگێکی جێگیر (هەر کەسە ڕەنگی خۆی)
    const tints = [
      Color(0xFF0E5E4E),
      Color(0xFF2D6BCF),
      Color(0xFFB4541A),
      Color(0xFF6A4BA8),
      Color(0xFF1E8E57),
      Color(0xFF8A5A2B),
    ];
    final t = title.trim();
    final c = tints[t.runes.fold<int>(0, (a, r) => a + r) % tints.length];
    final empty = CircleAvatar(
      radius: radius,
      backgroundColor: t.isEmpty ? Colors.grey.withValues(alpha: 0.2) : c.withValues(alpha: 0.14),
      child: t.isEmpty
          ? Icon(Icons.person_rounded, size: radius, color: AppColors.muted)
          : Text(
              String.fromCharCode(t.runes.first),
              style: TextStyle(color: AppColors.fg(c), fontWeight: FontWeight.w800, fontSize: radius * 0.85, height: 1.1),
            ),
    );
    if (p == null) return empty;
    return FutureBuilder<String?>(
      future: AttendanceService.docUrl(p),
      builder: (context, snap) {
        final url = snap.data;
        if (url == null) return empty;
        return GestureDetector(
          onTap: () => showImageViewer(context, url, title),
          child: CircleAvatar(radius: radius, backgroundImage: NetworkImage(url)),
        );
      },
    );
  }
}

/// پیشاندانی وێنە بە گەورەیی، بە توانای زووم
void showImageViewer(BuildContext context, String url, String title) =>
    showPhotoViewer(context, NetworkImage(url), title: title);

/// ⏰ کاتی بەسەرچوون: سوور ئەگەر بەسەرچووە، پرتەقاڵی ئەگەر لە ٣٠ ڕۆژدا
class _ExpiryChip extends StatelessWidget {
  const _ExpiryChip({this.on, this.onTap, this.compact = false});

  final DateTime? on;
  final VoidCallback? onTap;

  /// تەنها ئایکۆن (ئەگەر دانەنراوە) یان ڕێکەوتی کورت
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final left = on == null ? null : DateTime(on!.year, on!.month, on!.day).difference(DateTime(today.year, today.month, today.day)).inDays;
    final c = left == null ? AppColors.muted : (left < 0 ? attRed : (left <= 30 ? attOrange : attGreen));
    if (compact && on == null) {
      return IconButton(
        tooltip: 'کاتی بەسەرچوون دابنێ',
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
        icon: Icon(Icons.add_alarm_rounded, size: 20, color: AppColors.muted),
      );
    }
    final text = compact
        ? (left! < 0 ? 'بەسەرچووە' : left <= 30 ? '$left ڕۆژ' : AttendanceService.dmy(on!))
        : on == null
        ? 'کاتی بەسەرچوون دابنێ'
        : left! < 0
            ? 'بەسەرچووە: ${AttendanceService.dmy(on!)}'
            : 'بەسەردەچێت: ${AttendanceService.dmy(on!)}${left <= 30 ? ' ($left ڕۆژ)' : ''}';
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: .10), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(on == null ? Icons.add_alarm_rounded : Icons.event_busy_rounded, size: 15, color: c),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w800, color: c)),
          ),
        ]),
      ),
    );
  }
}

/// بەڵگەنامەی دوو ڕوو: پێشەوە و پشتەوە لە یەک کارتدا
class _DocPairTile extends StatelessWidget {
  const _DocPairTile({required this.name, this.front, this.back, this.onDelete, this.onExpiry, this.single = false});

  final String name;
  final WorkerDocument? front, back;
  final VoidCallback? onDelete, onExpiry;

  /// یەک وێنە (بێ پێشەوە/پشتەوە)
  final bool single;

  Widget _side(BuildContext context, WorkerDocument? d, String label) => Expanded(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AspectRatio(
        aspectRatio: single ? 2.1 : 1.55,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: d == null
              ? Container(
                  color: AppColors.paper,
                  alignment: Alignment.center,
                  child: Text('نییە', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
                )
              : FutureBuilder<String?>(
                  future: AttendanceService.docUrl(d.path),
                  builder: (context, snap) {
                    final url = snap.data;
                    if (url == null) {
                      return Container(
                        color: AppColors.paper,
                        child: Center(child: Icon(Icons.image_rounded, color: AppColors.muted)),
                      );
                    }
                    return InkWell(
                      onTap: () => showImageViewer(context, url, label.isEmpty ? name : '$name — $label'),
                      child: single
                          ? Container(
                              color: AppColors.paper,
                              child: Image.network(url, fit: BoxFit.contain),
                            )
                          : Image.network(url, fit: BoxFit.cover),
                    );
                  },
                ),
        ),
      ),
      if (label.isNotEmpty) ...[
      const SizedBox(height: 4),
      Text(label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
      ],
    ]),
  );

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    padding: const EdgeInsets.fromLTRB(10, 8, 6, 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: attGreen.withValues(alpha: .1), borderRadius: BorderRadius.circular(9)),
          child: Icon(docKindIcons[name] ?? Icons.description_rounded, size: 18, color: attGreen),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
        ),
        if ((front ?? back)?.expiresOn != null || onExpiry != null)
          _ExpiryChip(on: front?.expiresOn ?? back?.expiresOn, onTap: onExpiry, compact: true),
        if (onDelete != null)
          IconButton(
            tooltip: 'سڕینەوە',
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline_rounded, size: 20, color: attRed),
          ),
      ]),
      const SizedBox(height: 6),
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 4),
        child: single
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _side(context, front, ''),
              ])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _side(context, front, 'پێشەوە'),
                const SizedBox(width: 8),
                _side(context, back, 'پشتەوە'),
              ]),
      ),
    ]),
  );
}

/// ناوی بەڵگەنامە: هەڵبژاردن لە لیست یان نووسین
class _DocTitleDialog extends StatefulWidget {
  const _DocTitleDialog({this.known = const []});

  /// ئەندامانی خێزان کە پێشتر بەڵگەنامەیان هەیە: (relation, person)
  final List<(String, String)> known;

  @override
  State<_DocTitleDialog> createState() => _DocTitleDialogState();
}

class _DocTitleDialogState extends State<_DocTitleDialog> {
  final _c = TextEditingController();
  final _person = TextEditingController();
  String? _picked;

  /// خاوەن: '' = خۆی
  String _relation = '';

  /// ئەندامێکی ناسراو هەڵبژێردراوە (ناوەکەی دیارە)
  bool _knownPicked = false;

  static const _icons = <String, IconData>{
    'کارتی نیشتمانی': Icons.badge_rounded,
    'کارتی زانیاری': Icons.contact_page_rounded,
    'کارتی دەنگدان': Icons.how_to_vote_rounded,
    'مۆڵەتی شۆفێری': Icons.directions_car_filled_rounded,
    'فۆرمی خۆراک': Icons.rice_bowl_rounded,
    'گرێبەستی کار': Icons.handshake_rounded,
    'بڕوانامە': Icons.school_rounded,
  };

  static const _relIcons = <String, IconData>{
    '': Icons.person_rounded,
    'spouse': Icons.favorite_rounded,
    'child': Icons.child_care_rounded,
    'father': Icons.elderly_rounded,
    'mother': Icons.elderly_woman_rounded,
    'other': Icons.groups_rounded,
  };

  String get _title => _c.text.trim().isNotEmpty ? _c.text.trim() : (_picked ?? '');

  bool get _ready => _title.isNotEmpty && (_relation.isEmpty || _person.text.trim().isNotEmpty);

  @override
  void dispose() {
    _c.dispose();
    _person.dispose();
    super.dispose();
  }

  Widget _step(String n, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.fill(attGreen), shape: BoxShape.circle),
            child: Text(n, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
          ),
          const SizedBox(width: 8),
          Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
        ]),
      );

  /// چوارگۆشەی خاوەن: ئایکۆن + ناو
  Widget _ownerTile(String r, String label, double w) {
    final sel = !_knownPicked && _relation == r;
    return SizedBox(
      width: w,
      child: Material(
        key: ValueKey('owner-${r.isEmpty ? 'self' : r}'),
        color: sel ? AppColors.fill(attGreen) : AppColors.wash,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => setState(() {
            _relation = r;
            if (_knownPicked || r.isEmpty) _person.clear();
            _knownPicked = false;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Icon(_relIcons[r] ?? Icons.person_rounded, size: 22, color: sel ? Colors.white : attGreen),
              const SizedBox(height: 3),
              Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: AppText.sm, color: sel ? Colors.white : AppColors.fg(Color(0xFF13221A)))),
            ]),
          ),
        ),
      ),
    );
  }

  /// 👪 بەڵگەنامەکە هی کێیە؟
  Widget _owner() {
    const rels = WorkerDocument.relations;
    final kids = [for (final (r, p) in widget.known) if (r == 'child') p];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _step('1', 'هی کێیە؟'),
      if (widget.known.isNotEmpty) ...[
        Text('ئەندامانی تۆمارکراو',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (r, p) in widget.known)
            Builder(builder: (_) {
              final sel = _knownPicked && _relation == r && _person.text.trim() == p;
              return Material(
                key: ValueKey('known-$r|$p'),
                color: sel ? AppColors.fill(attGreen) : AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  onTap: () => setState(() {
                    _relation = r;
                    _person.text = p;
                    _knownPicked = true;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: sel ? attGreen : AppColors.soft(Color(0xFFDCE7E0))),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_relIcons[r] ?? Icons.person_rounded, size: 16, color: sel ? Colors.white : attGreen),
                      const SizedBox(width: 5),
                      Text('${rels[r] ?? r}: $p',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: AppText.sm,
                              color: sel ? Colors.white : AppColors.fg(Color(0xFF13221A)))),
                    ]),
                  ),
                ),
              );
            }),
        ]),
        const SizedBox(height: 10),
        Text('یان کەسێکی نوێ',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
      ],
      LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 16) / 3;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in rels.entries) _ownerTile(e.key, e.value, w),
        ]);
      }),
      if (_relation.isNotEmpty && !_knownPicked) ...[
        const SizedBox(height: 10),
        TextField(
          controller: _person,
          maxLength: 80,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'ناوی ${rels[_relation]}',
            prefixIcon: Icon(_relIcons[_relation] ?? Icons.badge_outlined, size: 20, color: attGreen),
            counterText: '',
            filled: true,
            fillColor: AppColors.paper,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              borderSide: BorderSide(color: attGreen, width: 1.6),
            ),
          ),
        ),
        if (_relation == 'child')
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 4),
            child: Row(children: [
              Icon(Icons.info_outline_rounded, size: 15, color: AppColors.muted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  kids.isEmpty
                      ? 'هەر منداڵێک بە ناوی خۆی جیا تۆمار دەکرێت؛ بۆ منداڵی دووەم دووبارە «منداڵ» هەڵبژێرە'
                      : 'منداڵەکانی پێشوو: ${kids.join('، ')} — ئەمە منداڵێکی نوێیە',
                  style: TextStyle(fontSize: AppText.xs, color: AppColors.muted),
                ),
              ),
            ]),
          ),
      ],
      const SizedBox(height: 18),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 700;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        constraints: const BoxConstraints(maxWidth: 580),
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // سەرپەڕە
            AttSheetHeader(
              title: 'بەڵگەنامەی نوێ',
              subtitle: 'خاوەن و جۆر هەڵبژێرە، پاشان وێنەکەی بگرە',
              accent: attGreen,
              icon: Icons.note_add_rounded,
              handle: false,
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _owner(),
                  _step('2', 'جۆری بەڵگەنامە'),
                  LayoutBuilder(builder: (context, c) {
                    final cols = wide ? 3 : 2;
                    final w = (c.maxWidth - 8 * (cols - 1)) / cols;
                    return Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final t in _docTitles)
                        SizedBox(
                          width: w,
                          child: _DocTypeCard(
                            label: t,
                            icon: _icons[t] ?? Icons.description_rounded,
                            note: _twoSided.contains(t) ? '2 ڕوو' : null,
                            selected: _picked == t && _c.text.trim().isEmpty,
                            onTap: () => setState(() {
                              _picked = t;
                              _c.clear();
                            }),
                          ),
                        ),
                    ]);
                  }),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _c,
                    maxLength: 120,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'یان ناوێکی تر بنووسە…',
                      prefixIcon: const Icon(Icons.edit_rounded, size: 20),
                      counterText: '',
                      filled: true,
                      fillColor: AppColors.paper,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        borderSide: BorderSide(color: attGreen, width: 1.6),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onPressed: !_ready ? null : () => Navigator.pop(context, (_title, _relation, _person.text.trim())),
                icon: const Icon(Icons.add_a_photo_rounded),
                label: Text(
                    _title.isEmpty
                        ? 'جۆرێک هەڵبژێرە'
                        : !_ready
                            ? 'ناوەکە بنووسە'
                            : 'دواتر: وێنەی «$_title»',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// کارتی جۆری بەڵگەنامە: ئایکۆن + ناو، بە ڕیزێکی کورت
class _DocTypeCard extends StatelessWidget {
  const _DocTypeCard({required this.label, required this.icon, required this.selected, required this.onTap, this.note});

  final String label;
  final String? note;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.soft(Color(0xFFE3F3E9)) : AppColors.wash,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: selected ? attGreen : AppColors.line, width: selected ? 2 : 1),
        ),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: selected ? AppColors.fill(attGreen) : AppColors.surface,
              borderRadius: BorderRadius.circular(11),
              border: selected ? null : Border.all(color: AppColors.line),
            ),
            child: Icon(selected ? Icons.check_rounded : icon, size: 20, color: selected ? Colors.white : attGreen),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: AppText.sm,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                      color: selected ? AppColors.fg(Color(0xFF0B3326)) : AppColors.fg(Color(0xFF13221A)))),
              if (note != null)
                Text(note!,
                    maxLines: 1,
                    style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

/// هەڵبژاردنی پیشە: چوارگۆشەیەکی بچووک بە ئایکۆن
class _JobTile extends StatelessWidget {
  const _JobTile({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? AppColors.fill(attGreen) : AppColors.wash,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: [
            Icon(icon, size: 22, color: selected ? Colors.white : AppColors.muted),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: AppText.sm,
                color: selected ? Colors.white : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// تابەکان لە سەرەوە دەمێننەوە کاتی سکرۆڵ
class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader({required this.child, required this.color, required this.extent});

  final Widget child;
  final Color color;
  final double extent;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      ColoredBox(color: color, child: Align(alignment: Alignment.center, child: child));

  @override
  bool shouldRebuild(_TabsHeader old) => true;
}
