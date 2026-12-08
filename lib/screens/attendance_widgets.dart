// lib/screens/attendance_widgets.dart
//
// بەشە هاوبەشەکانی شاشەکانی ئامادەنەبوون (چاودێر و ئەدمین).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../services/attendance_service.dart';
import '../services/fine_doc_pdf.dart';
import '../services/duty_service.dart' show WorkerShift;

const attGreen = Color(0xFF14563C); // سەوزی شارەوانی (بۆ «ئامادە» یش)
const attRed = Color(0xFFD2483C);
const attOrange = Color(0xFFE0651C); // پرتەقاڵی جلی کرێکاران
const attBlue = Color(0xFF2D6BCF);

void attSnack(BuildContext context, String msg, {bool ok = true}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: ok ? attGreen : attRed,
    content: Text(msg, textDirection: TextDirection.rtl),
  ));
}

/// 🕐 هەموو کاتێک بە ١٢ کاتژمێری: "1:30 د.ن" (نەک "13:30")
String attTime(DateTime t) => attPretty(_hm24(t));

String _hm24(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "13:30" ← "1:30 د.ن"؛ بەتاڵ ← "—"
String attPretty(String hhmm) {
  final p = hhmm.split(':');
  final h = p.length == 2 ? int.tryParse(p[0]) : null;
  if (h == null) return '—';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${p[1].padLeft(2, '0')} ${h < 12 ? 'ب.ن' : 'د.ن'}';
}

/// کات بە شێوەی ١٢ کاتژمێری: "1:30 د.ن"
String attClock(DateTime t) => attTime(t);

/// "5:30 ب.ن – 11:30 ب.ن"، یان بەتاڵ ئەگەر کات دانەنرابێت
String attShiftHours(WorkerShift s) =>
    s.start.isEmpty && s.end.isEmpty ? '' : '${attPretty(s.start)} – ${attPretty(s.end)}';

/// 135 خولەک ← "2 کاتژمێر و 15 خولەک"
String attDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h == 0) return '$m خولەک';
  return m == 0 ? '$h کاتژمێر' : '$h کاتژمێر و $m خولەک';
}

Widget attErrorView(String msg, VoidCallback retry) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(children: [
        const Icon(Icons.wifi_off_rounded, size: 40, color: attRed),
        const SizedBox(height: 8),
        Text(msg, textAlign: TextAlign.center),
        TextButton(onPressed: retry, child: const Text('هەوڵدانەوە')),
      ]),
    );

Widget attEmptyView(IconData icon, String msg) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(children: [
        Icon(icon, size: 48, color: Colors.grey),
        const SizedBox(height: 10),
        Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
    );

/// پرسیاری «دڵنیایت؟» پێش کارێکی نەگەڕاوە (سڕینەوە، هەڵوەشاندنەوە). true = بەڵێ
Future<bool> attConfirm(BuildContext context,
    {required String title, String message = '', String action = 'سڕینەوە', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        icon: Icon(danger ? Icons.delete_outline_rounded : Icons.help_outline_rounded,
            color: danger ? attRed : attGreen, size: 32),
        title: Text(title, textAlign: TextAlign.center),
        content: message.isEmpty ? null : Text(message, textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: danger ? attRed : attGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ),
  );
  return r == true;
}

/// دەقێک وەردەگرێت؛ null = پاشگەزبوونەوە
Future<String?> promptText(BuildContext context,
    {required String title, String hint = '', String action = 'باشە', String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 300,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(action)),
        ],
      ),
    ),
  );
}

/// ✏️ چاودێر: داوای چاککردنی هاتوو/نەهاتوو بۆ ئەدمین. → هۆکار، یان null
/// [nowPresent]: نیشانەی ئێستا؛ داواکە پێچەوانەکەیەتی.
Future<String?> showCorrectionDialog(BuildContext context, {required String name, required bool nowPresent}) {
  final c = TextEditingController();
  const quick = ['بە هەڵە نیشانم کرد', 'دواتر هات', 'لە شوێنێکی تر کاری دەکرد'];
  Widget state(String label, bool present, {bool faded = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: (present ? attGreen : attRed).withValues(alpha: faded ? .08 : .14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: (present ? attGreen : attRed).withValues(alpha: faded ? .2 : .6)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
          Text(present ? '✓ هاتوو' : '✕ نەهاتوو',
              style: TextStyle(fontWeight: FontWeight.w900, color: present ? attGreen : attRed,
                  decoration: faded ? TextDecoration.lineThrough : null)),
        ]),
      );
  return showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('داوای چاککردن — $name'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('کاتی ناردن تەواو بووە؛ گۆڕانکاری وەک پێشنیار دەچێت بۆ ئەدمین و دوای پەسەندکردن جێبەجێ دەبێت.',
                  style: TextStyle(fontSize: 12.5, color: Colors.black54)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: state('ئێستا', nowPresent, faded: true)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.arrow_back_rounded, color: Colors.black45),
                ),
                Expanded(child: state('دەبێت ببێت', !nowPresent)),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final q in quick)
                  ActionChip(
                    label: Text(q, style: const TextStyle(fontSize: 12.5)),
                    onPressed: () => set(() => c.text = q),
                  ),
              ]),
              const SizedBox(height: 6),
              TextField(
                controller: c,
                maxLength: 300,
                onChanged: (_) => set(() {}),
                decoration: const InputDecoration(labelText: 'هۆکار (پێویستە)'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton.icon(
              onPressed: c.text.trim().length < 2 ? null : () => Navigator.pop(ctx, c.text.trim()),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('ناردن بۆ ئەدمین'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// تۆمارکردنی ئیزافی کار یان لێبڕین بۆ کرێکارێک. true = تۆمار کرا.
/// لێبڕین: هۆکار لە لیستی ئەدمین هەڵدەبژێردرێت و بڕەکەی خۆکارانە دادەنرێت.
/// [admin] نەبێت (چاودێر) بڕی هۆکارەکانی لیست ناگۆڕدرێت؛ «هۆکاری تر» ڕوونکردنەوەی دەوێت.
Future<bool?> showAdjustmentDialog(
  BuildContext context, {
  required int workerId,
  required String workerName,
  required String kind,
  required List<AttShift> shifts,
  String? shift,
  bool admin = false,
  Future<List<FineReason>> Function()? reasonsLoader,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _AdjustmentDialog(
      workerId: workerId,
      workerName: workerName,
      kind: kind,
      shifts: shifts,
      shift: shift,
      admin: admin,
      reasonsLoader: reasonsLoader ?? AttendanceService.fineReasons,
    ),
  );
}

class _AdjustmentDialog extends StatefulWidget {
  const _AdjustmentDialog({
    required this.workerId,
    required this.workerName,
    required this.kind,
    required this.shifts,
    required this.admin,
    required this.reasonsLoader,
    this.shift,
  });

  final int workerId;
  final String workerName;
  final String kind;
  final List<AttShift> shifts;
  final String? shift;
  final bool admin;
  final Future<List<FineReason>> Function() reasonsLoader;

  @override
  State<_AdjustmentDialog> createState() => _AdjustmentDialogState();
}

class _AdjustmentDialogState extends State<_AdjustmentDialog> {
  late String _kind = widget.kind;
  late String? _shift = widget.shift;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  List<FineReason>? _reasons;

  /// 📷 بەڵگە: وێنە و شوێن (ئارەزوومەندانە)
  Uint8List? _photo;
  Position? _pos;
  bool _locating = false;

  Future<void> _takePhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1280, imageQuality: 70);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) setState(() => _photo = b);
      if (_pos == null) _locate(); // شوێنەکەش لەگەڵ وێنەکە
    } catch (e) {
      debugPrint('⚠️ fine photo: $e');
    }
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      if (mounted) setState(() => _pos = p);
    } catch (e) {
      debugPrint('⚠️ fine location: $e');
      if (mounted) attSnack(context, 'شوێن نەدۆزرایەوە — GPS هەڵبکە', ok: false);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// null = «هۆکاری تر»
  FineReason? _reason;
  bool _other = false;

  @override
  void initState() {
    super.initState();
    widget.reasonsLoader().then((r) {
      if (mounted) setState(() => _reasons = r);
    }).catchError((Object e) {
      debugPrint('⚠️ fine reasons: $e');
      if (mounted) setState(() => _reasons = const []);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _deduction => _kind == 'deduction';

  /// ئیزافی بە ڕۆژ (بڕەکە سێرڤەر لە مووچەی شەفتەکەوە دەیژمێرێت)
  bool _byDays = true;
  bool get _days => !_deduction && _byDays;

  /// بڕەکە دەستکاری دەکرێت؟ (ئیزافی، ئەدمین، یان «هۆکاری تر»)
  bool get _amountEditable => !_deduction || widget.admin || _reason == null;

  void _pickReason(FineReason? r) {
    setState(() {
      _reason = r;
      _other = r == null;
      if (r != null) _amount.text = '${r.amount.round()}';
      if (r == null && !widget.admin) _amount.clear();
    });
  }

  Future<void> _save() async {
    final amount = num.tryParse(_amount.text.replaceAll(',', '').trim());
    if (_days) {
      if (amount == null || amount <= 0 || amount > 31) {
        attSnack(context, 'ژمارەی ڕۆژەکان بنووسە (١ تا ٣١)', ok: false);
        return;
      }
      await _store(amount: 1, days: amount);
      return;
    }
    if (_deduction && _reason == null && !_other && (_reasons?.isNotEmpty ?? false)) {
      attSnack(context, 'هۆکارێک هەڵبژێرە', ok: false);
      return;
    }
    if (amount == null || amount <= 0) {
      attSnack(context, 'بڕەکە بنووسە', ok: false);
      return;
    }
    if (_deduction && _reason == null && !widget.admin && _note.text.trim().length < 3) {
      attSnack(context, 'بۆ «هۆکاری تر» ڕوونکردنەوە بنووسە', ok: false);
      return;
    }
    await _store(amount: amount);
  }

  Future<void> _store({required num amount, num? days}) async {
    setState(() => _saving = true);
    try {
      final saved = await AttendanceService.addAdjustment(
        workerId: widget.workerId,
        kind: _kind,
        amount: amount,
        days: days,
        date: _date,
        shift: _shift,
        note: _note.text,
        reasonId: _deduction ? _reason?.id : null,
        photo: _deduction ? _photo : null,
        lat: _deduction ? _pos?.latitude : null,
        lng: _deduction ? _pos?.longitude : null,
      );
      if (!mounted) return;
      // لێبڕین: پێشنیاری چاپکردنی بەڵگەنامە (تەنها ئەدمین؛ چاودێر دوای ناردن وێنەکە نابینێتەوە)
      if (_deduction && widget.admin) await _offerPrint(saved);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('⚠️ adjustment: $e');
      if (mounted) {
        setState(() => _saving = false);
        attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
      }
    }
  }

  Future<void> _offerPrint(AttAdjustment a) async {
    final print = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تۆمار کرا ✅'),
          content: const Text('بەڵگەنامەی لێبڕین (PDF) دروست بکەیت؟ دەتوانیت چاپی بکەیت و بیدەیت بە کرێکارەکە.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نا، سوپاس')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: const Text('بەڵگەنامە'),
            ),
          ],
        ),
      ),
    );
    if (print != true) return;
    try {
      final teams = await AttendanceService.teams().catchError((Object _) => <AttTeam>[]);
      await FineDocPdf.share(
        a,
        teamName: teams.where((t) => t.key == a.team).map((t) => t.name).firstOrNull ?? a.team,
        shiftName: widget.shifts.where((s) => s.key == a.shift).map((s) => s.name).firstOrNull ?? '',
      );
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  }

  /// بەشی بەڵگە: وێنە و شوێن
  Widget _evidence() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFF2F5F3), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('بەڵگە (ئارەزوومەندانە)', style: TextStyle(fontWeight: FontWeight.w800)),
          const Text('وێنەی شوێنەکە و لۆکەیشن، بۆ بەڵگەنامەی چاپکراو', style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 8),
          Row(children: [
            if (_photo != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(_photo!, width: 64, height: 64, fit: BoxFit.cover),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                OutlinedButton.icon(
                  onPressed: _saving ? null : _takePhoto,
                  icon: Icon(_photo == null ? Icons.photo_camera_rounded : Icons.cameraswitch_rounded, size: 18),
                  label: Text(_photo == null ? 'وێنە' : 'وێنەی تر'),
                ),
                OutlinedButton.icon(
                  onPressed: _saving || _locating ? null : _locate,
                  icon: _locating
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_pos == null ? Icons.my_location_rounded : Icons.location_on_rounded,
                          size: 18, color: _pos == null ? null : attGreen),
                  label: Text(_pos == null ? 'لۆکەیشن' : 'لۆکەیشن ✓'),
                ),
              ]),
            ),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final reasons = _reasons;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.workerName),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'overtime', label: Text('ئیزافی کار')),
                  ButtonSegment(value: 'deduction', label: Text('لێبڕین')),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 12),
              if (_deduction) ...[
                const Text('هۆکار', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                if (reasons == null)
                  const LinearProgressIndicator()
                else
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final r in reasons)
                      ChoiceChip(
                        label: Text('${r.title} (${AttendanceService.money(r.amount)})'),
                        selected: _reason?.id == r.id,
                        onSelected: (_) => _pickReason(r),
                      ),
                    ChoiceChip(label: const Text('هۆکاری تر'), selected: _other, onSelected: (_) => _pickReason(null)),
                  ]),
                const SizedBox(height: 12),
              ],
              if (!_deduction && !widget.admin)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: attOrange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'ئیزافی پێشنیارە: دەچێت بۆ ئەدمین و تا پەسەندی نەکات لە مووچەدا هەژمار ناکرێت.',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              if (!_deduction) ...[
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('بە ڕۆژ')),
                    ButtonSegment(value: false, label: Text('بە پارە')),
                  ],
                  selected: {_byDays},
                  onSelectionChanged: (s) => setState(() {
                    _byDays = s.first;
                    _amount.clear();
                  }),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _amount,
                enabled: _days || _amountEditable,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  _days ? FilteringTextInputFormatter.allow(RegExp(r'^\d{0,2}(\.5?)?')) : FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: InputDecoration(
                  labelText: _days ? 'ژمارەی ڕۆژ (بۆ نموونە ٦ = ٥ هەینی + ١ پشوو)' : 'بڕ (دینار)',
                  border: const OutlineInputBorder(),
                  helperText: _days
                      ? 'بڕەکە خۆکارانە: مووچەی ڕۆژێک × ژمارەی ڕۆژ'
                      : (_amountEditable ? null : 'بڕەکە لەلایەن بەڕێوەبەرەوە دیاری کراوە'),
                ),
              ),
              const SizedBox(height: 10),
              if (widget.shifts.length > 1)
                DropdownButtonFormField<String?>(
                  initialValue: _shift,
                  decoration: const InputDecoration(labelText: 'شەفت', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('دیاری نەکراو')),
                    for (final s in widget.shifts) DropdownMenuItem(value: s.key, child: Text(s.name)),
                  ],
                  onChanged: (v) => setState(() => _shift = v),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_month_rounded),
                label: Text('بەروار: ${AttendanceService.dmy(_date)}'),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime.now().subtract(const Duration(days: 62)),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (d != null) setState(() => _date = d);
                },
              ),
              const SizedBox(height: 10),
              if (_deduction) _evidence(),
              TextField(
                controller: _note,
                maxLength: 300,
                decoration: InputDecoration(
                  labelText: _deduction && _other && !widget.admin ? 'ڕوونکردنەوە (پێویستە)' : 'تێبینی (ئارەزوومەندانە)',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: _saving ? null : _save, child: const Text('تۆمارکردن')),
        ],
      ),
    );
  }
}

/// فۆرمی کرێکار: ناو، مۆبایل و شەفتەکان. ئەگەر [withSalary] بێت مووچەی
/// هەر شەفتێکیش دەپرسێت (ئەدمین). ئەنجام: null = پاشگەزبوونەوە.
class AttWorkerForm {
  const AttWorkerForm({required this.name, required this.phone, required this.shifts, this.note = '', this.job});

  final String name;
  final String phone;
  final String note;
  final List<AttShiftSalary> shifts;

  /// `worker` | `driver` | `supervisor` (تەنها لە فۆرمی ئەدمین)
  final String? job;
}

Future<AttWorkerForm?> showWorkerForm(
  BuildContext context, {
  required String title,
  required List<AttShift> shifts,
  bool withSalary = false,
  bool editableName = true,
  String noteLabel = 'تێبینی',
  AttWorkerForm? initial,
  String action = 'پاشەکەوت',
}) {
  return showDialog<AttWorkerForm>(
    context: context,
    builder: (_) => _WorkerFormDialog(
      title: title,
      shifts: shifts,
      withSalary: withSalary,
      editableName: editableName,
      noteLabel: noteLabel,
      initial: initial,
      action: action,
    ),
  );
}

class _WorkerFormDialog extends StatefulWidget {
  const _WorkerFormDialog({
    required this.title,
    required this.shifts,
    required this.withSalary,
    required this.editableName,
    required this.noteLabel,
    required this.action,
    this.initial,
  });

  final String title;
  final List<AttShift> shifts;
  final bool withSalary;
  final bool editableName;
  final String noteLabel;
  final String action;
  final AttWorkerForm? initial;

  @override
  State<_WorkerFormDialog> createState() => _WorkerFormDialogState();
}

class _WorkerFormDialogState extends State<_WorkerFormDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _phone = TextEditingController(text: widget.initial?.phone ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late String _job = widget.initial?.job ?? 'worker';
  final Map<String, bool> _on = {};
  final Map<String, TextEditingController> _salary = {};

  /// IQD | USD بۆ هەر شەفتێک
  final Map<String, String> _currency = {};

  @override
  void initState() {
    super.initState();
    for (final s in widget.shifts) {
      final cur = widget.initial?.shifts.where((x) => x.shift == s.key).firstOrNull;
      _on[s.key] = cur != null || (widget.initial == null && s == widget.shifts.first);
      _salary[s.key] = TextEditingController(text: cur == null || cur.salary == 0 ? '' : '${cur.salary.round()}');
      _currency[s.key] = cur?.currency ?? 'IQD';
    }
  }

  void _ok() {
    if (_name.text.trim().length < 2) {
      attSnack(context, 'ناوی کرێکار بنووسە', ok: false);
      return;
    }
    final shifts = [
      for (final s in widget.shifts)
        if (_on[s.key] == true)
          AttShiftSalary(s.key, num.tryParse(_salary[s.key]!.text.trim()) ?? 0, currency: _currency[s.key]!),
    ];
    if (shifts.isEmpty) {
      attSnack(context, 'لانیکەم یەک شەفت هەڵبژێرە', ok: false);
      return;
    }
    Navigator.pop(
        context, AttWorkerForm(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          note: _note.text.trim(),
          shifts: shifts,
          job: widget.withSalary ? _job : null,
        ));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                enabled: widget.editableName,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'ناوی سیانی', border: OutlineInputBorder()),
              ),
              TextField(
                controller: _phone,
                enabled: widget.editableName,
                keyboardType: TextInputType.phone,
                maxLength: 30,
                decoration: const InputDecoration(labelText: 'ژمارەی مۆبایل (ئارەزوومەندانە)', border: OutlineInputBorder()),
              ),
              if (widget.withSalary) ...[
                const Text('پیشە', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final e in jobNames.entries) ButtonSegment(value: e.key, label: Text(e.value)),
                  ],
                  selected: {_job},
                  onSelectionChanged: (s) => setState(() => _job = s.first),
                ),
                if (_job == 'supervisor')
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('چاودێر لە لیستی ئامادەنەبوون و نەخشەدا نییە؛ تەنها پرۆفایل و مووچەی هەیە.',
                        style: TextStyle(fontSize: 11.5)),
                  ),
                const SizedBox(height: 10),
              ],
              const Text('شەفتەکان', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final s in widget.shifts) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _on[s.key],
                  title: Text(s.name),
                  onChanged: (v) => setState(() => _on[s.key] = v ?? false),
                ),
                if (widget.withSalary && _on[s.key] == true)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _salary[s.key],
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: InputDecoration(
                            labelText: 'مووچەی مانگانەی ${s.name}',
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // دینار یان دۆلار (دۆلار بە نرخی هەر مانگێک دەکرێتە دینار)
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'IQD', label: Text('دینار')),
                          ButtonSegment(value: 'USD', label: Text('\$')),
                        ],
                        selected: {_currency[s.key]!},
                        onSelectionChanged: (v) => setState(() => _currency[s.key] = v.first),
                      ),
                    ]),
                  ),
              ],
              const SizedBox(height: 6),
              TextField(
                controller: _note,
                maxLength: 300,
                decoration: InputDecoration(labelText: widget.noteLabel, border: const OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: _ok, child: Text(widget.action)),
        ],
      ),
    );
  }
}

/// چیپی دۆخی داواکاری
Widget attRequestStatusChip(String status) {
  final (label, color) = switch (status) {
    'approved' => ('پەسەندکرا', attGreen),
    'rejected' => ('ڕەتکرایەوە', attRed),
    _ => ('چاوەڕوانی ئەدمین', attOrange),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
  );
}

/// فۆرمی داوای مۆڵەت
class LeaveForm {
  const LeaveForm({required this.from, required this.to, required this.kind, this.note = '', this.shift});

  final DateTime from;
  final DateTime to;
  final String kind;
  final String note;

  /// null = هەموو شەفتەکان
  final String? shift;
}

Future<LeaveForm?> showLeaveForm(BuildContext context,
    {required String title, required DateTime today, List<AttShift> shifts = const [], bool pastAllowed = false}) {
  return showDialog<LeaveForm>(
    context: context,
    builder: (_) => _LeaveDialog(title: title, today: today, shifts: shifts, pastAllowed: pastAllowed),
  );
}

class _LeaveDialog extends StatefulWidget {
  const _LeaveDialog({required this.title, required this.today, required this.shifts, required this.pastAllowed});

  final String title;
  final DateTime today;
  final List<AttShift> shifts;
  final bool pastAllowed;

  @override
  State<_LeaveDialog> createState() => _LeaveDialogState();
}

class _LeaveDialogState extends State<_LeaveDialog> {
  late DateTime _from = DateTime(widget.today.year, widget.today.month, widget.today.day);
  late DateTime _to = _from;
  String _kind = 'sick';
  String? _shift;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(bool from) async {
    final first = widget.pastAllowed ? DateTime(widget.today.year - 1) : _from.subtract(const Duration(days: 7));
    final d = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: from ? first : _from,
      lastDate: widget.today.add(const Duration(days: 180)),
    );
    if (d == null) return;
    setState(() {
      if (from) {
        _from = d;
        if (_to.isBefore(d)) _to = d;
      } else {
        _to = d;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = _to.difference(_from).inDays + 1;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('جۆری مۆڵەت', style: TextStyle(fontWeight: FontWeight.w800)),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in leaveKinds.entries)
                ChoiceChip(label: Text(e.value), selected: _kind == e.key, onSelected: (_) => setState(() => _kind = e.key)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pick(true),
                  child: Text('لە ${AttendanceService.dmy(_from)}'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pick(false),
                  child: Text('تا ${AttendanceService.dmy(_to)}'),
                ),
              ),
            ]),
            Text('$days ڕۆژ', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (widget.shifts.length > 1) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _shift,
                decoration: const InputDecoration(labelText: 'شەفت', border: OutlineInputBorder(), isDense: true),
                items: [
                  const DropdownMenuItem(value: null, child: Text('هەموو شەفتەکان')),
                  for (final s in widget.shifts) DropdownMenuItem(value: s.key, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _shift = v),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'هۆکار / تێبینی', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('پاشگەزبوونەوە')),
          FilledButton(
            onPressed: () => Navigator.pop(
                context, LeaveForm(from: _from, to: _to, kind: _kind, note: _note.text, shift: _shift)),
            child: const Text('ناردن'),
          ),
        ],
      ),
    );
  }
}

/// چیپی دۆخی مۆڵەت
Widget leaveStatusChip(String status) {
  final (label, color) = switch (status) {
    'approved' => ('پەسەندکرا', attGreen),
    'rejected' => ('ڕەتکرایەوە', attRed),
    'cancelled' => ('هەڵوەشێنرایەوە', Colors.grey),
    _ => ('چاوەڕوانی ئەدمین', attOrange),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
  );
}

/// دۆخی کرێکار بەپێی ئەپ (بۆ ڕەنگکردنی لیست):
/// 🟢 هات (دوگمەی کاری داگرت) • 🔴 نەهات • 🔵 مۆڵەت • ⚪ بێ مۆبایل (بە چاو بپشکنە)
enum AppPresence { came, notCame, leave, noPhone }

AppPresence appPresence({required bool onLeave, required bool hasPhone, required bool started}) {
  if (onLeave) return AppPresence.leave;
  if (started) return AppPresence.came;
  if (!hasPhone) return AppPresence.noPhone;
  return AppPresence.notCame;
}

Color presenceColor(AppPresence p) => switch (p) {
      AppPresence.came => attGreen,
      AppPresence.notCame => attRed,
      AppPresence.leave => attBlue,
      AppPresence.noPhone => Colors.blueGrey,
    };

/// ڕێنمایی ڕەنگەکان + ژمارەکان
Widget presenceLegend(Map<AppPresence, int> counts) {
  Widget item(AppPresence p, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: presenceColor(p), shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text('$label ${counts[p] ?? 0}', style: TextStyle(color: presenceColor(p), fontWeight: FontWeight.w800)),
      ]);
  return Wrap(spacing: 14, runSpacing: 6, children: [
    item(AppPresence.came, 'هاتوون'),
    item(AppPresence.notCame, 'نەهاتوون'),
    item(AppPresence.leave, 'مۆڵەت'),
    if ((counts[AppPresence.noPhone] ?? 0) > 0) item(AppPresence.noPhone, 'بێ مۆبایل'),
  ]);
}

/// هەڵەی سێرڤەر بە کوردی (بۆ نموونە مانگی داخراو)؛ ئەگەرنا [fallback]
String friendlyError(Object e, [String fallback = 'هەڵەیەک ڕوویدا']) {
  final s = '$e';
  if (s.contains('month_closed')) return 'ئەم مانگە داخراوە 🔒 — ئەدمین دەبێت سەرەتا لە «ڕاپۆرتی مانگ» بیکاتەوە';
  if (s.contains('row-level security') || s.contains('42501')) return 'ڕێگەت پێ نەدراوە';
  if (s.contains('SocketException') || s.contains('Failed host lookup') || s.contains('ClientException')) {
    return 'ئینتەرنێت نییە';
  }
  return fallback;
}

/// ماوە بە کوردی: «٤٥ خولەک» یان «١ کاتژمێر و ٢٠ خولەک»
String attMinutes(int minutes) {
  if (minutes < 60) return '$minutes خولەک';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h کاتژمێر' : '$h کاتژمێر و $m خولەک';
}
