// lib/screens/worker_profile_screen.dart
//
// 🪪 پرۆفایلی کرێکار:
//   • ئەدمین: وێنە، پیشە (کرێکار/شۆفێر)، مۆبایل، ڕۆژی دامەزراندن، شەفت و مووچە،
//     زانیاری کەسی (کارتی نیشتمانی، لەدایکبوون، ناونیشان، کەسی پەیوەندی)،
//     خانەی زیادە (هەر شتێکی تر)، و بەڵگەنامەکان (وێنەی کارتی نیشتمانی، ...).
//   • چاودێر: تەنها وێنە، ناو، پیشە، مۆبایل و شەفت.
//   • کرێکار خۆی: هەمووی دەبینێت بەڵام ناتوانێت بیگۆڕێت.
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/attendance_service.dart';
import 'admin/audit_screen.dart';
import 'attendance_widgets.dart';
import 'worker_month_screen.dart';

enum ProfileMode { admin, supervisor, self }

/// بەڵگەنامە باوەکان بۆ هەڵبژاردنی خێرا
const _docTitles = [
  'کارتی نیشتمانی - پێشەوە',
  'کارتی نیشتمانی - پشتەوە',
  'کارتی زانیاری',
  'مۆڵەتی شۆفێری',
  'گرێبەستی کار',
  'بڕوانامە',
];

class WorkerProfileScreen extends StatefulWidget {
  const WorkerProfileScreen({
    super.key,
    required this.workerId,
    required this.mode,
    this.teams = const [],
    this.shifts = const [],
    this.shiftHours = const {},
    this.loader,
  });

  /// کاتی کاری هەر شەفتێک (کرێکار بۆ خۆی): key ← "5:00 ب.ن – 1:00 د.ن"
  final Map<String, String> shiftHours;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<(AttWorker?, WorkerPrivate?, List<WorkerDocument>)> Function()? loader;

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
  bool _error = false;
  bool _saving = false;
  bool _dirty = false;

  // ئەدمین: خانەکان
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

  /// کرێکار بۆ خۆی: وێنەی سەرەکی، بەڵگەنامەکان و تێبینییە زیادەکانی ئەدمین نابینێت
  /// (تەنها زانیارییەکانی کار و زانیاری کەسی بۆ دڵنیابوونەوە لە ڕاستییان)
  bool get _self => widget.mode == ProfileMode.self;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_phone, _title, _food, _group, _nationalId, _address, _emName, _emPhone, for (final (a, b) in _extra) ...[a, b]]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final (w, p, docs) = widget.loader != null
          ? await widget.loader!()
          : (
              await AttendanceService.worker(widget.workerId),
              _private ? await AttendanceService.workerPrivate(widget.workerId) : null,
              _private && !_self ? await AttendanceService.documents(widget.workerId) : const <WorkerDocument>[],
            );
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
    setState(() => _saving = true);
    try {
      await AttendanceService.saveWorkerProfile(w.id,
          job: _job,
          hireDate: _hireDate,
          phone: _phone.text,
          hasPhone: _hasPhone,
          foreignWorker: _foreign,
          title: _title.text,
          foodAllowance: num.tryParse(_food.text.trim()) ?? 0,
          payrollGroup: _group.text,
          payMode: _payMode);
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
  Future<XFile?> _pickImage({required bool document}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Wrap(children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('کامێرا'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('گەلەری'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ]),
        ),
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

  Future<void> _addDocument() async {
    final w = _w;
    if (w == null) return;
    final title = await showDialog<String>(context: context, builder: (_) => const _DocTitleDialog());
    if (title == null || title.trim().isEmpty || !mounted) return;
    final x = await _pickImage(document: true);
    if (x == null) return;
    setState(() => _saving = true);
    try {
      await AttendanceService.addDocument(w.id, title, await x.readAsBytes());
      final docs = await AttendanceService.documents(w.id);
      if (mounted) setState(() => _docs = docs);
    } catch (e) {
      debugPrint('⚠️ document: $e');
      if (mounted) attSnack(context, 'بەڵگەنامەکە بار نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteDocument(WorkerDocument d) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('سڕینەوەی «${d.title}»؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: attRed),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('سڕینەوە'),
            ),
          ],
        ),
      ),
    );
    if (yes != true) return;
    try {
      await AttendanceService.deleteDocument(d);
      setState(() => _docs = _docs.where((x) => x.id != d.id).toList());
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
          id: w.id, team: w.team, name: f.name, phone: f.phone, note: f.note, job: f.job, shifts: f.shifts);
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

  String _shiftName(String key) =>
      widget.shifts.where((s) => s.key == key).map((s) => s.name).firstOrNull ?? key;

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
              child: AlertDialog(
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
          appBar: AppBar(
            backgroundColor: attGreen,
            foregroundColor: Colors.white,
            centerTitle: true,
            title: Text(_job == 'supervisor' ? 'پرۆفایلی چاودێر' : 'پرۆفایلی کرێکار',
                style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          floatingActionButton: _admin && _dirty
              ? FloatingActionButton.extended(
                  backgroundColor: attGreen,
                  foregroundColor: Colors.white,
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('پاشەکەوتکردن'),
                )
              : null,
          body: _error
              ? attErrorView('نەتوانرا بار بکرێت', _load)
              : w == null
                  ? const Center(child: CircularProgressIndicator())
                  : Stack(children: [
                      _body(w),
                      if (_saving) const LinearProgressIndicator(),
                    ]),
        ),
      ),
    );
  }

  Widget _body(AttWorker w) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 96),
      children: [
        // ── سەرپەڕە ──
        Center(
          child: Stack(children: [
            DocImage(path: w.photo, radius: 56, title: w.name),
            if (_admin)
              Positioned(
                bottom: 0,
                left: 0,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: attGreen,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: _saving ? null : _changePhoto,
                    icon: const Icon(Icons.photo_camera_rounded, size: 18, color: Colors.white),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Text(w.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
          _chip(
              jobNames[_job] ?? 'کرێکار',
              switch (_job) {
                'driver' => Icons.local_shipping_rounded,
                'supervisor' => Icons.badge_rounded,
                'staff' => Icons.business_center_rounded,
                _ => Icons.cleaning_services_rounded,
              },
              attBlue),
          if (widget.teams.isNotEmpty) _chip(_teamName(w.team), Icons.groups_rounded, attGreen),
          if (!w.active) _chip('لابراوە', Icons.block_rounded, attRed),
        ]),
        if (w.phone.isNotEmpty) ...[
          const SizedBox(height: 8),
          Center(
            child: OutlinedButton.icon(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: w.phone.replaceAll(RegExp(r'[^\d+]'), ''))),
              icon: const Icon(Icons.call_rounded),
              label: Text(w.phone, textDirection: TextDirection.ltr),
            ),
          ),
        ],
        const SizedBox(height: 14),

        // ── وێنەی سەرەکی ──
        if (!w.isSupervisor && w.hasPhone)
          _section('وێنەی سەرەکی (بۆ بەراورد)', Icons.face_retouching_natural_rounded, [
            Row(children: [
              if (!_self) ...[
                DocImage(path: w.faceRef, radius: 34, title: w.name),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  switch (w.faceStatus) {
                    'approved' => '✅ پەسەندکراوە',
                    'pending' => '⏳ چاوەڕێی پەسەندکردن',
                    'rejected' => _self ? '❌ ڕەتکراوەتەوە؛ دەبێت دووبارە وێنە بگریت' : '❌ ڕەتکراوەتەوە؛ کرێکار دەبێت دووبارە وێنە بگرێت',
                    _ => 'هێشتا وێنەی نەگرتووە (لە ئەپەکەی خۆیدا داوای لێ دەکرێت)',
                  },
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ]),
            if (_admin && w.faceStatus != 'none')
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () async {
                    final r = await AttendanceService.resetFaceRef(w.id);
                    if (!mounted) return;
                    attSnack(context, r == 'ok' ? 'کرێکار دەبێت وێنەیەکی نوێ بگرێت' : 'هەڵەیەک ڕوویدا', ok: r == 'ok');
                    _load();
                  },
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('داوای وێنەی نوێ بکە'),
                ),
              ),
          ]),

        // ── کار ──
        _section('کار', Icons.work_rounded, [
          if (_admin)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.history_rounded),
                label: const Text('گۆڕانکارییەکانی ئەم کەسە'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AuditScreen(workerId: w.id, title: 'گۆڕانکارییەکان — ${w.name}'),
                )),
              ),
            ),
          if (_admin) ...[
            // ChoiceChip لەبری SegmentedButton: لە مۆبایلی بچووکیش وشەکان نابڕدرێن
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (value, label, icon) in const [
                ('worker', 'کرێکار', Icons.cleaning_services_rounded),
                ('driver', 'شۆفێر', Icons.local_shipping_rounded),
                ('supervisor', 'چاودێر', Icons.badge_rounded),
                ('staff', 'ستاف', Icons.business_center_rounded),
              ])
                ChoiceChip(
                  avatar: Icon(icon, size: 18),
                  label: Text(label),
                  selected: _job == value,
                  showCheckmark: false,
                  onSelected: (_) {
                    setState(() => _job = value);
                    _changed();
                  },
                ),
            ]),
            if (_job == 'staff')
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('ستافی ئیدارە (ژمێریار، فیتەر، پاسەوان...): تەنها لە لیستی مووچەدایە، نەک ئامادەنەبوون و نەخشە.',
                    style: TextStyle(fontSize: 12)),
              ),
            const SizedBox(height: 10),
            _field(_title, 'ناونیشانی کار (بۆ لیستی مووچە، ئارەزوومەندانە)'),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DropdownButtonFormField<String>(
                initialValue: _payMode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'شێوەی مووچە', isDense: true, border: OutlineInputBorder()),
                items: [for (final e in payModes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) {
                  setState(() => _payMode = v ?? 'attendance');
                  _changed();
                },
              ),
            ),
            _field(_food, 'دەرماڵەی خواردنی مانگانە (دینار)', keyboard: TextInputType.number, ltr: true),
            _field(_group, 'پەڕەی تایبەت لە لیستی مووچە (بۆ نموونە شارەوانی) — بەتاڵ = ئاسایی'),
            _field(_phone, 'ژمارەی مۆبایل', keyboard: TextInputType.phone, ltr: true),
            _dateRow('ڕۆژی دامەزراندن', _hireDate, (d) => _hireDate = d, firstYear: 1990),
            if (_job != 'supervisor')
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Icon(_hasPhone ? Icons.smartphone_rounded : Icons.phonelink_erase_rounded,
                    color: _hasPhone ? attGreen : attOrange),
                title: const Text('مۆبایلی زیرەکی هەیە'),
                subtitle: const Text('ئەگەر نەیبێت (بۆ نموونە کرێکاری بەتەمەن)، ئەپ بەکارناهێنێت و چاودێر ئامادەنەبوونی تۆمار دەکات',
                    style: TextStyle(fontSize: 12)),
                value: _hasPhone,
                onChanged: (v) {
                  setState(() => _hasPhone = v);
                  _changed();
                },
              ),
            if (_job == 'worker')
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.public_rounded, color: attBlue),
                title: const Text('کرێکاری بیانی'),
                subtitle: const Text('لە لیستی مووچەدا لە پەڕەی «ژینگەی بیانی» دادەنرێت', style: TextStyle(fontSize: 12)),
                value: _foreign,
                onChanged: (v) {
                  setState(() => _foreign = v);
                  _changed();
                },
              ),
          ] else if (_hireDate != null || !_self)
            _line('ڕۆژی دامەزراندن', _hireDate == null ? '—' : AttendanceService.ymd(_hireDate!)),
          const Divider(),
          for (final s in w.shifts) ...[
            _line(_shiftName(s.shift), _admin ? s.label : (widget.shiftHours[s.shift] ?? '✓')),
            if (_admin && widget.teams.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  const Icon(Icons.groups_rounded, size: 18, color: attBlue),
                  const SizedBox(width: 6),
                  Text('تیمی ${_shiftName(s.shift)}:', style: const TextStyle(fontSize: 13)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String?>(
                      isExpanded: true,
                      value: s.team == w.team ? null : s.team,
                      items: [
                        DropdownMenuItem(value: null, child: Text('هەمان تیم (${_teamName(w.team)})')),
                        for (final t in widget.teams)
                          if (t.key != w.team) DropdownMenuItem(value: t.key, child: Text(t.name)),
                      ],
                      onChanged: (v) => _setShiftTeam(s.shift, v),
                    ),
                  ),
                ]),
              ),
          ],
          if (w.shifts.isEmpty) const Text('هیچ شەفتێکی نییە'),
          if (w.shifts.isNotEmpty)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => WorkerMonthScreen(
                    workerId: w.id,
                    name: w.name,
                    teamName: widget.teams.isEmpty ? '' : _teamName(w.team),
                    shifts: widget.shifts,
                  ),
                )),
                icon: const Icon(Icons.calendar_month_rounded),
                label: const Text('ڕۆژژمێری ئامادەنەبوون'),
              ),
            ),
          if (_admin)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: _editShifts,
                icon: const Icon(Icons.edit_rounded),
                label: const Text('ناو، شەفت و مووچە'),
              ),
            ),
        ]),

        if (_private) ...[
          // ── زانیاری کەسی ──
          _section('زانیاری کەسی', Icons.badge_rounded, [
            if (_admin) ...[
              _field(_nationalId, 'ژمارەی کارتی نیشتمانی', keyboard: TextInputType.number, ltr: true),
              _dateRow('ڕۆژی لەدایکبوون', _birthDate, (d) => _birthDate = d, firstYear: 1940),
              _field(_address, 'ناونیشان (گەڕەک، شەقام)'),
              _field(_emName, 'کەسی پەیوەندی بۆ کاتی پێویست'),
              _field(_emPhone, 'ژمارەی کەسی پەیوەندی', keyboard: TextInputType.phone, ltr: true),
            ] else ...[
              // خانە بەتاڵەکان پیشان نادرێن
              if (_nationalId.text.isNotEmpty) _line('ژمارەی کارتی نیشتمانی', _nationalId.text),
              if (_birthDate != null) _line('ڕۆژی لەدایکبوون', AttendanceService.ymd(_birthDate!)),
              if (_address.text.isNotEmpty) _line('ناونیشان', _address.text),
              if (_emName.text.isNotEmpty || _emPhone.text.isNotEmpty)
                _line('کەسی پەیوەندی', [_emName.text, _emPhone.text].where((x) => x.isNotEmpty).join(' — ')),
              if (_nationalId.text.isEmpty && _birthDate == null && _address.text.isEmpty && _emName.text.isEmpty)
                const Text('هێشتا تۆمار نەکراوە — ئەگەر پێویستە، بە چاودێرەکەت بڵێ'),
            ],
          ]),

          // ── خانەی زیادە (تێبینی ئەدمین — کرێکار نایبینێت) ──
          if (!_self)
          _section('زانیاری زیاتر', Icons.playlist_add_rounded, [
            if (_extra.isEmpty) Text(_admin ? 'بۆ نموونە: جۆری خوێن، قەبارەی جلوبەرگ، ژمارەی حساب...' : '—'),
            for (final (i, (l, v)) in _extra.indexed)
              _admin
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(flex: 2, child: _miniField(l, 'ناونیشان')),
                        const SizedBox(width: 6),
                        Expanded(flex: 3, child: _miniField(v, 'زانیاری')),
                        IconButton(
                          onPressed: () {
                            setState(() => _extra.removeAt(i));
                            _changed();
                          },
                          icon: const Icon(Icons.remove_circle_outline_rounded, color: attRed),
                        ),
                      ]),
                    )
                  : _line(l.text, v.text),
            if (_admin)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() => _extra.add((TextEditingController(), TextEditingController())));
                    _changed();
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('خانەیەکی نوێ'),
                ),
              ),
          ]),

          // ── بەڵگەنامەکان (تەنها ئەدمین) ──
          if (!_self)
          _section('بەڵگەنامەکان', Icons.folder_shared_rounded, [
            if (_docs.isEmpty) Text(_admin ? 'وێنەی کارتی نیشتمانی و بەڵگەنامەکانی تر زیاد بکە' : '—'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.2,
              children: [
                for (final d in _docs)
                  _DocTile(doc: d, onDelete: _admin ? () => _deleteDocument(d) : null),
              ],
            ),
            if (_admin)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: _saving ? null : _addDocument,
                  icon: const Icon(Icons.add_photo_alternate_rounded),
                  label: const Text('بەڵگەنامەی نوێ'),
                ),
              ),
          ]),
        ],
      ],
    );
  }

  Widget _chip(String text, IconData icon, Color color) => Chip(
        avatar: Icon(icon, size: 16, color: color),
        label: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
        backgroundColor: color.withValues(alpha: 0.1),
        side: BorderSide.none,
      );

  Widget _section(String title, IconData icon, List<Widget> children) => Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon, color: attGreen),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5))),
            ]),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );

  Widget _field(TextEditingController c, String label, {TextInputType? keyboard, bool ltr = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          textDirection: ltr ? TextDirection.ltr : null,
          onChanged: (_) => _changed(),
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
        ),
      );

  Widget _miniField(TextEditingController c, String hint) => TextField(
        controller: c,
        onChanged: (_) => _changed(),
        decoration: InputDecoration(hintText: hint, isDense: true, border: const OutlineInputBorder()),
      );

  Widget _dateRow(String label, DateTime? value, void Function(DateTime?) set, {required int firstYear}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OutlinedButton.icon(
          onPressed: () async {
            final d = await _pickDate(value, firstYear: firstYear);
            if (d != null) {
              setState(() => set(d));
              _changed();
            }
          },
          icon: const Icon(Icons.calendar_month_rounded),
          label: Text('$label: ${value == null ? '—' : AttendanceService.ymd(value)}'),
        ),
      );

  Widget _line(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(a, style: TextStyle(color: Theme.of(context).hintColor))),
          Expanded(flex: 3, child: Text(b.isEmpty ? '—' : b, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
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
    const tints = [Color(0xFF0E5E4E), Color(0xFF2D6BCF), Color(0xFFB4541A), Color(0xFF6A4BA8), Color(0xFF1E8E57), Color(0xFF8A5A2B)];
    final t = title.trim();
    final c = tints[t.runes.fold<int>(0, (a, r) => a + r) % tints.length];
    final empty = CircleAvatar(
      radius: radius,
      backgroundColor: t.isEmpty ? Colors.grey.withValues(alpha: 0.2) : c.withValues(alpha: 0.14),
      child: t.isEmpty
          ? Icon(Icons.person_rounded, size: radius, color: Colors.grey)
          : Text(String.fromCharCode(t.runes.first),
              style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: radius * 0.85, height: 1.1)),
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
void showImageViewer(BuildContext context, String url, String title) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, textDirection: TextDirection.rtl),
      ),
      body: InteractiveViewer(maxScale: 5, child: Center(child: Image.network(url))),
    ),
  ));
}

class _DocTile extends StatelessWidget {
  const _DocTile({required this.doc, this.onDelete});

  final WorkerDocument doc;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: FutureBuilder<String?>(
        future: AttendanceService.docUrl(doc.path),
        builder: (context, snap) {
          final url = snap.data;
          return InkWell(
            onTap: url == null ? null : () => showImageViewer(context, url, doc.title),
            onLongPress: onDelete,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: url == null
                    ? const Center(child: Icon(Icons.image_rounded, color: Colors.grey))
                    : Image.network(url, fit: BoxFit.cover),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Row(children: [
                  Expanded(
                    child: Text(doc.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  if (onDelete != null)
                    InkWell(onTap: onDelete, child: const Icon(Icons.delete_outline_rounded, size: 18, color: attRed)),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// ناوی بەڵگەنامە: هەڵبژاردن لە لیست یان نووسین
class _DocTitleDialog extends StatefulWidget {
  const _DocTitleDialog();

  @override
  State<_DocTitleDialog> createState() => _DocTitleDialogState();
}

class _DocTitleDialogState extends State<_DocTitleDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('چ بەڵگەنامەیەکە؟'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in _docTitles) ActionChip(label: Text(t), onPressed: () => Navigator.pop(context, t)),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _c,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'یان ناوێکی تر بنووسە', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(context, _c.text), child: const Text('دواتر')),
        ],
      ),
    );
  }
}
