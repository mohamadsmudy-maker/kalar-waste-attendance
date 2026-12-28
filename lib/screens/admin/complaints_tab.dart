// lib/screens/admin/complaints_tab.dart
//
// 📣 سکاڵاکان: شوێنێک کە زبڵی لێ کۆ نەکراوەتەوە.
//   سەرپەرشتیار یان چاودێر تۆماری دەکات (تەلەفۆنی هاووڵاتی، یان لە مەیدان) و بۆ تیمێک دیاری دەکرێت.
//   چاودێری ئەو تیمە دوای پاککردنەوە «چارەسەر کرا» دادەگرێت.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/attendance_service.dart';
import '../../services/digits.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_window.dart';

class ComplaintsTab extends StatefulWidget {
  const ComplaintsTab({super.key, required this.teams, this.isAdmin = true, this.onChanged, this.preview});

  /// تیمەکانی ئەم بەکارهێنەرە (چاودێر: تەنها تیمەکانی خۆی)
  final List<AttTeam> teams;
  final bool isAdmin;
  final VoidCallback? onChanged;
  final List<Complaint>? preview;

  @override
  State<ComplaintsTab> createState() => _ComplaintsTabState();
}

class _ComplaintsTabState extends State<ComplaintsTab> with AutomaticKeepAliveClientMixin {
  List<Complaint>? _items;
  bool _error = false;
  String? _status = 'open';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _items = widget.preview;
    if (_items == null) _load();
  }

  /// ژمارەی دوایین بارکردن: وەڵامی فلتەرێکی کۆن کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  Future<void> _load() async {
    if (widget.preview != null) return;
    final req = ++_req;
    setState(() {
      _error = false;
      _items = null;
    });
    try {
      final l = await ComplaintService.list(status: _status);
      if (mounted && req == _req) setState(() => _items = l);
    } catch (e) {
      debugPrint('⚠️ complaints: $e');
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  String _teamName(String? key) => key == null
      ? 'بێ تیم'
      : widget.teams.firstWhere((t) => t.key == key, orElse: () => AttTeam(key: key, name: key)).name;

  static String ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes} خولەک لەمەوبەر';
    if (d.inHours < 24) return '${d.inHours} کاتژمێر لەمەوبەر';
    return '${d.inDays} ڕۆژ لەمەوبەر';
  }

  Future<void> _resolve(Complaint c, String status) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AttAlert(
        title: Text(status == 'done' ? 'چارەسەر کرا' : 'ڕەتکردنەوە'),
        content: TextField(
          controller: note,
          maxLength: 300,
          decoration: InputDecoration(labelText: status == 'done' ? 'تێبینی (بۆ نموونە: پاک کرایەوە)' : 'هۆکار'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تۆمارکردن')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => ComplaintService.setStatus(c.id, status, note: note.text),
        status == 'done' ? 'تۆمار کرا ✅' : 'ڕەتکرایەوە');
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    try {
      await f();
      if (mounted) attSnack(context, done);
      widget.onChanged?.call();
      await _load();
    } catch (e) {
      debugPrint('⚠️ complaint: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _add() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => _ComplaintDialog(teams: widget.teams, isAdmin: widget.isAdmin),
    );
    if (added == true) {
      widget.onChanged?.call();
      if (_status != 'open') setState(() => _status = 'open');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'complaint-add',
        onPressed: _add,
        icon: const Icon(Icons.add_location_alt_rounded),
        label: const Text('سکاڵای نوێ'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
          children: [
            Row(children: [
              for (final (k, v, icon, label, color) in [
                ('cmp-open', 'open', Icons.pending_actions_rounded, 'کراوە', AppColors.hiVisText),
                ('cmp-done', 'done', Icons.task_alt_rounded, 'چارەسەرکراو', AppColors.present),
                ('cmp-all', null, Icons.all_inbox_rounded, 'هەموو', AppColors.brand),
              ]) ...[
                if (v != 'open') const SizedBox(width: 8),
                Expanded(
                  child: AttKpiTile(
                    key: Key(k),
                    icon: icon,
                    label: label,
                    count: _status == v ? _items?.length : null,
                    color: color,
                    selected: _status == v,
                    onTap: () {
                      if (_status == v) return;
                      setState(() => _status = v);
                      _load();
                    },
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 10),
            if (_error)
              attErrorView('سکاڵاکان بار نەکران', _load, card: true)
            else if (items == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (items.isEmpty)
              attEmptyView(Icons.mark_chat_read_rounded,
                  _status == 'open' ? 'هیچ سکاڵایەکی کراوە نییە' : 'هیچ سکاڵایەک نییە', card: true)
            else ...[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 2, 4, 4),
                child: Text('${items.length} سکاڵا',
                    style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
              ),
              attCardGrid([for (final c in items) _card(c)], even: true),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card(Complaint c) {
    final (label, color) = switch (c.status) {
      'done' => ('چارەسەر کرا', AppColors.present),
      'rejected' => ('ڕەتکرایەوە', AppColors.muted),
      _ => ('کراوە', AppColors.hiVisText),
    };
    final hasPhoto = c.photo != null;
    final hasMap = c.lat != null && c.lng != null;
    final hasCall = c.citizenPhone.isNotEmpty;
    final hasActions = hasPhoto || hasMap || hasCall || c.open || widget.isAdmin;
    Widget chip(IconData icon, String text, VoidCallback onTap) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: ActionChip(
            avatar: Icon(icon, size: 17, color: AppColors.brand),
            label: Text(text),
            labelStyle: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.brand),
            backgroundColor: AppColors.mint,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
            visualDensity: VisualDensity.compact,
            onPressed: onTap,
          ),
        );
    return Container(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Container(
        decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: color, width: 4))),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // سەر: شوێن، تیم، کات، دۆخ
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(Icons.location_on_rounded, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.area, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                Text('${_teamName(c.team)} • ${complaintSources[c.source] ?? c.source} • ${ago(c.createdAt)}',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.xl)),
              child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
            ),
          ]),
          if (c.description.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text(c.description, style: const TextStyle(fontSize: AppText.md, height: 1.45)),
            ),
          if (c.citizenName.isNotEmpty || c.citizenPhone.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Icon(Icons.person_rounded, size: 17, color: AppColors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('هاووڵاتی: ${[c.citizenName, c.citizenPhone].where((s) => s.isNotEmpty).join(' — ')}',
                      style: const TextStyle(fontSize: AppText.sm)),
                ),
              ]),
            ),
          if (!c.open)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(c.status == 'done' ? Icons.task_alt_rounded : Icons.block_rounded, size: 17, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${c.resolvedBy.isEmpty ? '' : '${c.resolvedBy} • '}'
                    '${c.took == null ? '' : 'لە ${_took(c.took!)}دا'}'
                    '${c.resolvedNote.isEmpty ? '' : ' — ${c.resolvedNote}'}',
                    style: TextStyle(fontSize: AppText.sm, color: color, fontWeight: FontWeight.w700),
                  ),
                ),
              ]),
            ),
          // کردارەکان
          if (hasActions) ...[
            const Divider(height: 20),
            Row(children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    if (hasPhoto) chip(Icons.image_rounded, 'وێنە', () => _showPhoto(c.photo!)),
                    if (hasMap)
                      chip(
                        Icons.place_rounded,
                        'نەخشە',
                        () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${c.lat},${c.lng}'),
                            mode: LaunchMode.externalApplication),
                      ),
                    if (hasCall)
                      chip(Icons.call_rounded, 'پەیوەندی', () => launchUrl(Uri(scheme: 'tel', path: c.citizenPhone))),
                  ]),
                ),
              ),
              if (c.open)
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                  onPressed: () => _resolve(c, 'done'),
                  icon: const Icon(Icons.task_alt_rounded, size: 19),
                  label: const Text('چارەسەر کرا'),
                ),
              if (widget.isAdmin)
                PopupMenuButton<String>(
                  tooltip: 'زیاتر',
                  onSelected: (v) => switch (v) {
                    'reject' => _resolve(c, 'rejected'),
                    'reopen' => _run(() => ComplaintService.setStatus(c.id, 'open'), 'کرایەوە'),
                    'delete' => _run(() => ComplaintService.delete(c.id), 'سڕایەوە'),
                    _ => null,
                  },
                  itemBuilder: (_) => [
                    if (c.open) const PopupMenuItem(value: 'reject', child: Text('ڕەتکردنەوە')),
                    if (!c.open) const PopupMenuItem(value: 'reopen', child: Text('کردنەوەی دووبارە')),
                    const PopupMenuItem(value: 'delete', child: Text('سڕینەوە')),
                  ],
                ),
            ]),
          ],
        ]),
      ),
    );
  }

  static String _took(Duration d) =>
      d.inHours < 1 ? '${d.inMinutes} خولەک' : d.inHours < 48 ? '${d.inHours} کاتژمێر' : '${d.inDays} ڕۆژ';

  Future<void> _showPhoto(String path) async {
    final url = await ComplaintService.photoUrl(path);
    if (!mounted || url == null) return;
    await showPhotoViewer(context, NetworkImage(url), title: 'وێنەی سکاڵا');
  }
}

class _ComplaintDialog extends StatefulWidget {
  const _ComplaintDialog({required this.teams, required this.isAdmin});

  final List<AttTeam> teams;
  final bool isAdmin;

  @override
  State<_ComplaintDialog> createState() => _ComplaintDialogState();
}

class _ComplaintDialogState extends State<_ComplaintDialog> {
  final _area = TextEditingController();
  final _desc = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  late String? _team = widget.teams.length == 1 ? widget.teams.first.key : null;
  String _source = 'phone';
  Uint8List? _photo;
  Position? _pos;
  bool _locating = false;
  bool _saving = false;

  Future<void> _pickPhoto(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1280, imageQuality: 70);
      if (x != null) {
        final b = await x.readAsBytes();
        if (mounted) setState(() => _photo = b);
      }
    } catch (e) {
      debugPrint('⚠️ complaint photo: $e');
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
      debugPrint('⚠️ complaint location: $e');
      if (mounted) attSnack(context, 'شوێن نەدۆزرایەوە — GPS هەڵبکە', ok: false);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    if (_area.text.trim().length < 2) {
      attSnack(context, 'ناوی شوێنەکە بنووسە', ok: false);
      return;
    }
    if (!widget.isAdmin && _team == null) {
      attSnack(context, 'تیمێک هەڵبژێرە', ok: false);
      return;
    }
    setState(() => _saving = true);
    try {
      await ComplaintService.add(
        area: _area.text,
        description: _desc.text,
        team: _team,
        lat: _pos?.latitude,
        lng: _pos?.longitude,
        photo: _photo,
        source: _source,
        citizenName: _name.text,
        citizenPhone: _phone.text,
      );
      if (mounted) {
        attSnack(context, 'سکاڵاکە تۆمار کرا ✅');
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('⚠️ add complaint: $e');
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AttAlert(
      title: const Text('سکاڵای نوێ'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _area,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'شوێن (گەڕەک، شەقام، نیشانە) *', counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _desc,
              maxLength: 600,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'چی ڕوویداوە؟', counterText: ''),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _team,
              decoration: const InputDecoration(labelText: 'تیم'),
              items: [
                if (widget.isAdmin) const DropdownMenuItem(value: null, child: Text('دواتر دیاری دەکرێت')),
                for (final t in widget.teams) DropdownMenuItem(value: t.key, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() => _team = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _source,
              decoration: const InputDecoration(labelText: 'سەرچاوە'),
              items: [for (final e in complaintSources.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _source = v ?? 'phone'),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _name, decoration: const InputDecoration(labelText: 'ناوی هاووڵاتی'))),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: const [LatinDigitsFormatter()],
                  decoration: const InputDecoration(labelText: 'مۆبایل'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              OutlinedButton.icon(
                onPressed: () => _pickPhoto(ImageSource.camera),
                icon: Icon(_photo == null ? Icons.photo_camera_rounded : Icons.check_circle_rounded),
                label: Text(_photo == null ? 'وێنە' : 'وێنە ✓'),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickPhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_rounded),
                label: const Text('لە گەلەری'),
              ),
              OutlinedButton.icon(
                onPressed: _locating ? null : _locate,
                icon: _locating
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_pos == null ? Icons.my_location_rounded : Icons.check_circle_rounded),
                label: Text(_pos == null ? 'شوێنی ئێستام' : 'شوێن ✓'),
              ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('پاشگەزبوونەوە')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('تۆمارکردن'),
        ),
      ],
    );
  }
}
