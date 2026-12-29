// lib/screens/staff_complaint_screen.dart
//
// 📣 سکاڵا بۆ سەرپەرشتیار (کرێکار و چاودێر): نووسین، وێنە یان دەنگ.
//   تەنها سەرپەرشتیار دەیبینێت و ناوی نێرەرەکەی لەگەڵدایە. پێش ناردن ئاگادار دەکرێتەوە کە
//   ئەوەی دەینووسێت یان دەیڵێت دەگاتە سەرپەرشتیار. لە خوارەوە سکاڵاکانی خۆی و دۆخەکەیان دەبینێت.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/once.dart';
import '../services/staff_complaint_service.dart';
import '../theme.dart';
import '../services/features.dart';
import '../widgets/pro_frame.dart';
import '../widgets/voice_note.dart';
import 'attendance_widgets.dart';

/// ئاگادارکردنەوەی پێش ناردن (لە سەرەوەی پەڕەکە و لە پرسیاری دڵنیابوونەوەدا)
const staffComplaintWarning = 'ئەم سکاڵایە ڕاستەوخۆ دەگاتە سەرپەرشتیار و ئەو دەیبینێت، و ناوەکەت لەگەڵیدا دەچێت. '
    'پێش ناردن ئاگاداری ئەوە بە کە چی دەنووسیت و چی دەڵێیت: تەنها ڕاستی بنووسە و قسەی ناشیرین مەکە.';

class StaffComplaintScreen extends StatefulWidget {
  const StaffComplaintScreen({super.key});

  @override
  State<StaffComplaintScreen> createState() => _StaffComplaintScreenState();
}

class _StaffComplaintScreenState extends State<StaffComplaintScreen> {
  final _text = TextEditingController();
  Uint8List? _photo;
  VoiceClip? _voice;
  bool _sending = false;

  /// هەمان کلیل تا سکاڵاکە دەگات (ئینتەرنێتی لاواز: دوو جار تۆمار نابێت)
  String _key = Once.newKey();

  List<StaffComplaint>? _mine;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await StaffComplaintService.mine();
      if (mounted) {
        setState(() {
          _mine = r;
          _error = null;
        });
      }
    } catch (e) {
      debugPrint('⚠️ my complaints: $e');
      if (mounted) setState(() => _error = friendlyError(e, 'سکاڵاکانت بار نەبوون'));
    }
  }

  bool get _ready => !_sending && (_text.text.trim().isNotEmpty || _photo != null || _voice != null);

  /// گۆڕینی ناوەڕۆک = سکاڵایەکی نوێ (کلیلی نوێ)
  void _changed(VoidCallback f) => setState(() {
        f();
        _key = Once.newKey();
      });

  Future<void> _pickPhoto(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 72);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) _changed(() => _photo = b);
    } catch (e) {
      debugPrint('⚠️ complaint photo: $e');
      if (mounted) attSnack(context, 'وێنەکە هەڵنەگیرا', ok: false);
    }
  }

  Future<void> _send() async {
    if (!_ready) return;
    final ok = await attConfirm(context,
        title: 'سکاڵاکە بنێرم بۆ سەرپەرشتیار؟', message: staffComplaintWarning, action: 'ناردن', danger: false);
    if (!ok || !mounted) return;
    setState(() => _sending = true);
    try {
      final r = await StaffComplaintService.send(body: _text.text, photo: _photo, voice: _voice, key: _key);
      if (!mounted) return;
      attSnack(context, StaffComplaintService.message(r), ok: r == 'ok');
      if (r == 'ok') {
        _text.clear();
        setState(() {
          _photo = null;
          _voice = null;
          _key = Once.newKey();
        });
        _load();
      }
    } catch (e) {
      debugPrint('⚠️ send complaint: $e');
      if (mounted) attSnack(context, friendlyError(e, 'سکاڵاکە نەنێردرا، دووبارە هەوڵ بدە'), ok: false);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(title: const Text('سکاڵا بۆ سەرپەرشتیار')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
                  _hero(),
                  const SizedBox(height: 14),
                  if (_f.staffComplaints) ...[
                    _warning(),
                    const SizedBox(height: 14),
                    _composer(),
                  ] else
                    _off(),
                  const SizedBox(height: 26),
                  _historyHead(),
                  const SizedBox(height: 10),
                  ..._history(),
                ]),
              ),
            ),
          ),
          // دوگمەی ناردن هەمیشە لە خوارەوە دیارە
          bottomNavigationBar: _f.staffComplaints ? _sendBar() : null,
        ),
      );

  Features get _f => FeatureService.current.value;

  /// ⏸ سەرپەرشتیار سکاڵای ڕاگرتووە (کۆنترۆڵ)
  Widget _off() => Container(
        key: const Key('complaint-off'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(children: [
          Icon(Icons.pause_circle_outline_rounded, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(StaffComplaintService.message('off'),
                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  /// 🟩 سەرەوە: سەوزی لۆگۆ، بە نیشانەی ئاڵتوونی
  Widget _hero() => ProHero(
        mark: true,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Row(children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: const Color(0x1FFFFFFF),
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.gold.withValues(alpha: .7), width: 1.4),
            ),
            child: const Icon(Icons.campaign_rounded, color: AppColors.goldSoft, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('دەنگت بگەیەنە',
                  style: TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              const Text('ڕاستەوخۆ بۆ سەرپەرشتیار، بە نووسین، وێنە یان دەنگ',
                  style: TextStyle(color: ProHero.soft, fontSize: AppText.sm, height: 1.5)),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (i, t) in const [
                  (Icons.edit_note_rounded, 'نووسین'),
                  (Icons.photo_camera_rounded, 'وێنە'),
                  (Icons.mic_rounded, 'دەنگ'),
                ])
                  Container(
                    padding: const EdgeInsets.fromLTRB(9, 4, 10, 4),
                    decoration: BoxDecoration(color: const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(99)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(i, size: 14, color: AppColors.goldSoft),
                      const SizedBox(width: 5),
                      Text(t, style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ]),
            ]),
          ),
        ]),
      );

  /// ⚠️ ئاگادارکردنەوە: کارتێکی سپی بە هێڵی پرتەقاڵی (خوێندنەوەی ئاسان)
  Widget _warning() => Container(
        key: const Key('complaint-warning'),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.warn.withValues(alpha: .35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 5, color: AppColors.warn),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: AppColors.warn.withValues(alpha: .12), shape: BoxShape.circle),
                    child: Icon(Icons.shield_outlined, size: 19, color: AppColors.fg(AppColors.warn)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('پێش ناردن بیخوێنەوە',
                          style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(AppColors.warn))),
                      const SizedBox(height: 3),
                      Text(staffComplaintWarning,
                          style: TextStyle(height: 1.65, fontSize: AppText.sm, color: AppColors.ink)),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      );

  /// ✍️ نووسین و پاشکۆکان لە یەک کارتدا
  Widget _composer() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _label(Icons.edit_note_rounded, 'سکاڵاکەت'),
          const SizedBox(height: 10),
          TextField(
            key: const Key('complaint-text'),
            controller: _text,
            enabled: !_sending,
            minLines: 5,
            maxLines: 10,
            maxLength: 2000,
            onChanged: (_) => _key = Once.newKey(),
            decoration: InputDecoration(
              hintText: 'چی ڕوویداوە؟ کەی و لە کوێ؟',
              filled: true,
              fillColor: AppColors.wash,
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide(color: AppColors.brand, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (_f.complaintPhoto || _f.complaintVoice) ...[
            _label(Icons.attach_file_rounded, 'پاشکۆ (ئارەزوومەندانە)'),
            const SizedBox(height: 10),
          ],
          if (_f.complaintPhoto) ...[_photoRow(), const SizedBox(height: 10)],
          if (_f.complaintVoice) VoiceRecordField(value: _voice, onChanged: (v) => _changed(() => _voice = v)),
        ]),
      );

  Widget _label(IconData i, String t) => Row(children: [
        Icon(i, size: 18, color: AppColors.brand),
        const SizedBox(width: 6),
        Text(t, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.ink)),
      ]);

  Widget _photoRow() {
    final p = _photo;
    if (p != null) {
      return Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Image.memory(p, height: 180, width: double.infinity, fit: BoxFit.cover),
        ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            child: IconButton(
              key: const Key('complaint-photo-remove'),
              tooltip: 'لابردنی وێنە',
              onPressed: _sending ? null : () => _changed(() => _photo = null),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ),
        ),
      ]);
    }
    return Row(children: [
      Expanded(
        child: _AttachTile(
          key: const Key('complaint-camera'),
          icon: Icons.photo_camera_rounded,
          label: 'وێنە بگرە',
          color: AppColors.leave,
          onTap: _sending ? null : () => _pickPhoto(ImageSource.camera),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _AttachTile(
          key: const Key('complaint-gallery'),
          icon: Icons.photo_library_rounded,
          label: 'لە گەلەری',
          color: const Color(0xFF7C4DCC),
          onTap: _sending ? null : () => _pickPhoto(ImageSource.gallery),
        ),
      ),
    ]);
  }

  /// 📨 دوگمەی ناردن: لە خوارەوەی شاشە، هەمیشە دیار
  Widget _sendBar() => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 608),
                child: FilledButton.icon(
                  key: const Key('complaint-send'),
                  onPressed: _ready ? _send : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    backgroundColor: AppColors.brand,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  icon: _sending
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded),
                  label: Text(_sending ? 'دەنێردرێت…' : 'ناردن بۆ سەرپەرشتیار',
                      style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _historyHead() => Row(children: [
        Text('سکاڵاکانم', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: AppColors.ink)),
        const SizedBox(width: 8),
        if (_mine case final l? when l.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(99)),
            child: Text('${l.length}',
                style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.deepText, fontSize: AppText.sm)),
          ),
      ]);

  List<Widget> _history() {
    if (_error != null) return [attErrorView(_error!, _load, card: true)];
    final l = _mine;
    if (l == null) return const [Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))];
    if (l.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(children: [
            Icon(Icons.mark_chat_read_outlined, size: 34, color: AppColors.muted.withValues(alpha: .6)),
            const SizedBox(height: 8),
            Text('هێشتا هیچ سکاڵایەکت نەناردووە', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          ]),
        ),
      ];
    }
    return [for (final c in l) _MyComplaintTile(c)];
  }
}

/// پاشکۆیەک: بازنەی ڕەنگاوڕەنگ + ناو
class _AttachTile extends StatelessWidget {
  const _AttachTile({super.key, required this.icon, required this.label, required this.color, this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: .07),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: color.withValues(alpha: .22)),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: color.withValues(alpha: .14), shape: BoxShape.circle),
                child: Icon(icon, color: AppColors.fg(color), size: 22),
              ),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(color))),
            ]),
          ),
        ),
      );
}

class _MyComplaintTile extends StatelessWidget {
  const _MyComplaintTile(this.c);

  final StaffComplaint c;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (c.status) {
      'new' => (AppColors.muted, Icons.schedule_send_rounded),
      'seen' => (AppColors.leave, Icons.done_all_rounded),
      _ => (attGreen, Icons.verified_rounded),
    };
    final parts = [
      if (c.hasPhoto) (Icons.image_rounded, 'وێنە'),
      if (c.hasVoice) (Icons.graphic_eq_rounded, 'دەنگ${c.voiceSeconds == null ? '' : ' (${voiceTime(c.voiceSeconds!)})'}'),
    ];
    return Container(
      key: ValueKey('my-complaint-${c.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icon, size: 17, color: AppColors.fg(color)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(staffComplaintWhen(c.at), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
            child: Text(c.statusLabel,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.fg(color))),
          ),
        ]),
        if (c.body != null) ...[
          const SizedBox(height: 10),
          Text(c.body!,
              maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(height: 1.6, color: AppColors.ink)),
        ],
        if (parts.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (i, t) in parts)
              Container(
                padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
                decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(i, size: 14, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Text(t, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
                ]),
              ),
          ]),
        ],
      ]),
    );
  }
}

Future<void> openStaffComplaint(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StaffComplaintScreen()));

String staffComplaintWhen(DateTime d) => '${d.day}/${d.month}/${d.year} • ${attTime(d)}';
