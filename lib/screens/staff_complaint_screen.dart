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
          appBar: AppBar(title: const Text('سکاڵا بۆ سەرپەرشتیار')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
                  _warning(),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('complaint-text'),
                    controller: _text,
                    enabled: !_sending,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 2000,
                    onChanged: (_) => _key = Once.newKey(),
                    decoration: const InputDecoration(
                      labelText: 'سکاڵاکەت',
                      hintText: 'چی ڕوویداوە؟ کەی و لە کوێ؟',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _photoRow(),
                  const SizedBox(height: 12),
                  VoiceRecordField(value: _voice, onChanged: (v) => _changed(() => _voice = v)),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('complaint-send'),
                    onPressed: _ready ? _send : null,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    icon: _sending
                        ? const SizedBox(
                            width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send_rounded),
                    label: Text(_sending ? 'دەنێردرێت…' : 'ناردن بۆ سەرپەرشتیار'),
                  ),
                  const SizedBox(height: 28),
                  Text('سکاڵاکانم', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: AppColors.ink)),
                  const SizedBox(height: 8),
                  ..._history(),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _warning() => Container(
        key: const Key('complaint-warning'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.soft(AppColors.warn),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.warn.withValues(alpha: .5)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.fg(AppColors.warn)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(staffComplaintWarning,
                style: TextStyle(height: 1.6, fontWeight: FontWeight.w700, color: AppColors.ink)),
          ),
        ]),
      );

  Widget _photoRow() {
    final p = _photo;
    if (p != null) {
      return Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Image.memory(p, width: 96, height: 96, fit: BoxFit.cover),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Text('وێنە زیاد کرا')),
        IconButton(
          key: const Key('complaint-photo-remove'),
          tooltip: 'لابردنی وێنە',
          onPressed: _sending ? null : () => _changed(() => _photo = null),
          icon: Icon(Icons.delete_outline_rounded, color: attRed),
        ),
      ]);
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      OutlinedButton.icon(
        key: const Key('complaint-camera'),
        onPressed: _sending ? null : () => _pickPhoto(ImageSource.camera),
        icon: const Icon(Icons.photo_camera_rounded),
        label: const Text('وێنە بگرە'),
      ),
      OutlinedButton.icon(
        key: const Key('complaint-gallery'),
        onPressed: _sending ? null : () => _pickPhoto(ImageSource.gallery),
        icon: const Icon(Icons.photo_library_rounded),
        label: const Text('لە گەلەری'),
      ),
    ]);
  }

  List<Widget> _history() {
    if (_error != null) return [attErrorView(_error!, _load, card: true)];
    final l = _mine;
    if (l == null) return const [Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))];
    if (l.isEmpty) {
      return [Text('هێشتا هیچ سکاڵایەکت نەناردووە', style: TextStyle(color: AppColors.muted))];
    }
    return [for (final c in l) _MyComplaintTile(c)];
  }
}

class _MyComplaintTile extends StatelessWidget {
  const _MyComplaintTile(this.c);

  final StaffComplaint c;

  @override
  Widget build(BuildContext context) {
    final seen = !c.isNew;
    final color = seen ? attGreen : AppColors.muted;
    final parts = [
      if (c.hasPhoto) 'وێنە',
      if (c.hasVoice) 'دەنگ${c.voiceSeconds == null ? '' : ' (${voiceTime(c.voiceSeconds!)})'}',
    ];
    return Card(
      key: ValueKey('my-complaint-${c.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(staffComplaintWhen(c.at), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ),
            Icon(seen ? Icons.done_all_rounded : Icons.done_rounded, size: 18, color: color),
            const SizedBox(width: 4),
            Text(c.statusLabel, style: TextStyle(fontWeight: FontWeight.w800, color: color)),
          ]),
          if (c.body != null) ...[
            const SizedBox(height: 6),
            Text(c.body!, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.5)),
          ],
          if (parts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(parts.join(' • '), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ],
        ]),
      ),
    );
  }
}

Future<void> openStaffComplaint(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StaffComplaintScreen()));

String staffComplaintWhen(DateTime d) => '${d.day}/${d.month}/${d.year} • ${attTime(d)}';
