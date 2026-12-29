// lib/screens/admin/staff_complaints_tab.dart
//
// 📣 سکاڵای کارمەندان (تەنها سەرپەرشتیار): نووسین، وێنە و دەنگ لە کرێکار و چاودێرانەوە.
//   «بینیم» نێرەرەکە دەزانێت کە سکاڵاکەی بینراوە؛ «چارەسەر کرا» بە تێبینییەکی ناوخۆیی (نێرەر نایبینێت).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/staff_complaint_service.dart';
import '../../theme.dart';
import '../../widgets/voice_note.dart';
import '../attendance_widgets.dart';
import '../staff_complaint_screen.dart' show staffComplaintWhen;

class StaffComplaintsTab extends StatefulWidget {
  const StaffComplaintsTab({super.key, this.onChanged});

  /// ژمارەی نوێکان گۆڕا (ئاگادارییەکانی پانێڵ نوێ دەکرێنەوە)
  final VoidCallback? onChanged;

  @override
  State<StaffComplaintsTab> createState() => _StaffComplaintsTabState();
}

class _StaffComplaintsTabState extends State<StaffComplaintsTab> with AutomaticKeepAliveClientMixin {
  /// null = هەموو
  String? _status = 'new';
  List<StaffComplaint>? _items;
  String? _error;
  final _busy = <int>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final want = _status;
    try {
      final r = await StaffComplaintService.list(status: want);
      if (mounted && want == _status) {
        setState(() {
          _items = r;
          _error = null;
        });
      }
    } catch (e) {
      debugPrint('⚠️ staff complaints: $e');
      if (mounted) setState(() => _error = friendlyError(e, 'سکاڵاکان بار نەبوون'));
    }
  }

  Future<void> _mark(StaffComplaint c, String status) async {
    String? note;
    if (status == 'done') {
      note = await _askNote(c);
      if (note == null) return;
    }
    setState(() => _busy.add(c.id));
    try {
      final r = await StaffComplaintService.mark(c.id, status, note: note);
      if (!mounted) return;
      if (r != 'ok') {
        attSnack(context, StaffComplaintService.message(r), ok: false);
      } else {
        attSnack(context, status == 'done' ? 'وەک چارەسەرکراو دانرا' : 'وەک بینراو دانرا');
        widget.onChanged?.call();
        await _load();
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy.remove(c.id));
    }
  }

  Future<String?> _askNote(StaffComplaint c) {
    final t = TextEditingController(text: c.adminNote ?? '');
    return showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('چارەسەر کرا'),
          content: TextField(
            key: const Key('staff-complaint-note'),
            controller: t,
            autofocus: true,
            maxLines: 4,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'تێبینی (ناوخۆیی، نێرەر نایبینێت)',
              hintText: 'چی کرا؟',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              key: const Key('staff-complaint-done-ok'),
              onPressed: () => Navigator.pop(ctx, t.text.trim()),
              child: const Text('پاشەکەوت'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, label) in const [('new', 'نوێ'), ('seen', 'بینراو'), ('done', 'چارەسەرکراو'), (null, 'هەموو')])
            ChoiceChip(
              key: ValueKey('staff-complaints-${v ?? 'all'}'),
              label: Text(label),
              selected: _status == v,
              onSelected: (_) {
                setState(() {
                  _status = v;
                  _items = null;
                });
                _load();
              },
            ),
        ]),
        const SizedBox(height: 8),
        Text('تەنها تۆ ئەم سکاڵایانە دەبینیت. نێرەر تەنها دەزانێت کە بینراوە.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        const SizedBox(height: 12),
        if (_error != null)
          attErrorView(_error!, _load, card: true)
        else if (items == null)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Icon(Icons.mark_chat_read_rounded, size: 48, color: AppColors.muted),
              const SizedBox(height: 8),
              Text(_status == 'new' ? 'هیچ سکاڵایەکی نوێ نییە' : 'هیچ سکاڵایەک نییە',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            ]),
          )
        else
          for (final c in items) _card(c),
      ]),
    );
  }

  Widget _card(StaffComplaint c) {
    final busy = _busy.contains(c.id);
    final (color, icon) = switch (c.status) {
      'new' => (attRed, Icons.fiber_new_rounded),
      'seen' => (AppColors.warn, Icons.visibility_rounded),
      _ => (attGreen, Icons.task_alt_rounded),
    };
    final status = switch (c.status) { 'new' => 'نوێ', 'seen' => 'بینراو', _ => 'چارەسەرکراو' };
    return Card(
      key: ValueKey('staff-complaint-${c.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              backgroundColor: AppColors.soft(AppColors.brand),
              child: Icon(c.senderRole == 'supervisor' ? Icons.badge_rounded : Icons.person_rounded, color: AppColors.brand),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.senderName, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.ink)),
                Text([c.roleLabel, ?c.team, staffComplaintWhen(c.at)].join(' • '),
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
            Chip(
              avatar: Icon(icon, size: 16, color: AppColors.fg(color)),
              label: Text(status, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(color))),
              backgroundColor: AppColors.soft(color),
              side: BorderSide.none,
              visualDensity: VisualDensity.compact,
            ),
          ]),
          if (c.body != null) ...[
            const SizedBox(height: 10),
            SelectableText(c.body!, style: TextStyle(height: 1.6, color: AppColors.ink)),
          ],
          if (c.photo != null || c.voice != null) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (c.photo != null) _Photo(path: c.photo!),
              if (c.voice != null)
                VoicePlayButton(url: () => StaffComplaintService.voiceUrl(c.voice!), seconds: c.voiceSeconds),
            ]),
          ],
          if (c.adminNote != null || c.seenBy != null) ...[
            const SizedBox(height: 10),
            Text(
              [
                if (c.seenBy != null) 'بینرا لەلایەن ${c.seenBy}${c.seenAt == null ? '' : ' • ${staffComplaintWhen(c.seenAt!)}'}',
                if (c.adminNote != null) 'تێبینی: ${c.adminNote}',
              ].join('\n'),
              style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.end, children: [
            if (c.phone != null)
              TextButton.icon(
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: c.phone)),
                icon: const Icon(Icons.call_rounded),
                label: const Text('پەیوەندی'),
              ),
            if (c.isNew)
              OutlinedButton.icon(
                key: ValueKey('staff-complaint-seen-${c.id}'),
                onPressed: busy ? null : () => _mark(c, 'seen'),
                icon: const Icon(Icons.visibility_rounded),
                label: const Text('بینیم'),
              ),
            if (c.status != 'done')
              FilledButton.icon(
                key: ValueKey('staff-complaint-done-${c.id}'),
                onPressed: busy ? null : () => _mark(c, 'done'),
                icon: const Icon(Icons.task_alt_rounded),
                label: const Text('چارەسەر کرا'),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// وێنەی سکاڵا: بچووک، کلیک = گەورە
class _Photo extends StatefulWidget {
  const _Photo({required this.path});

  final String path;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late final Future<Uint8List> _bytes = StaffComplaintService.photoBytes(widget.path);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, s) {
          final b = s.data;
          return InkWell(
            onTap: b == null
                ? null
                : () => showDialog<void>(
                      context: context,
                      builder: (ctx) => Dialog(
                        child: InteractiveViewer(child: Image.memory(b, fit: BoxFit.contain)),
                      ),
                    ),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Container(
              width: 120,
              height: 90,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: AppColors.soft(AppColors.muted), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: b != null
                  ? Image.memory(b, fit: BoxFit.cover)
                  : Center(
                      child: s.hasError
                          ? Icon(Icons.broken_image_rounded, color: AppColors.muted)
                          : const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
            ),
          );
        },
      );
}
