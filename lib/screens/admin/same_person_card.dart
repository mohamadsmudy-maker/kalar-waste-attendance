// lib/screens/admin/same_person_card.dart
//
// 👤 «دوو مووچە، یەک کەس» لە پرۆفایلی کرێکار (سەرپەرشتیار): دوو تۆماری هەمان کەس پێکەوە
// دەبەسترێن، بۆیە بە یەک باج و یەک سکان هەردوو مووچەکە پێکەوە دەدرێن.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/digits.dart';
import '../../services/ops_service.dart' show normName;
import '../../services/same_person.dart';
import '../../theme.dart';
import '../../widgets/app_window.dart';
import '../../widgets/identity_qr.dart';
import '../attendance_widgets.dart';

class SamePersonCard extends StatefulWidget {
  const SamePersonCard({super.key, required this.worker});

  final AttWorker worker;

  @override
  State<SamePersonCard> createState() => _SamePersonCardState();
}

class _SamePersonCardState extends State<SamePersonCard> {
  /// null = هێشتا نەهاتووە، یان سێرڤەر هێشتا ئەم بەشەی نییە
  List<PersonRecord>? _rows;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await SamePerson.records(widget.worker.id);
      if (mounted) setState(() => _rows = r);
    } catch (e) {
      debugPrint('⚠️ same person: $e');
    }
  }

  Future<void> _run(Future<String> Function() job, String done) async {
    setState(() => _busy = true);
    try {
      final r = await job();
      if (!mounted) return;
      attSnack(context, r == 'ok' ? done : SamePerson.message(r), ok: r == 'ok');
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link() async {
    final w = widget.worker;
    final known = {w.id, for (final r in _rows ?? const <PersonRecord>[]) r.id};
    setState(() => _busy = true);
    List<AttWorker> people;
    try {
      people = (await SamePerson.people()).where((p) => !known.contains(p.id)).toList();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'لیستی کەسەکان نەهات'), ok: false);
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    final other = await showAppWindow<AttWorker>(context, (_) => _PersonPicker(name: w.name, people: people));
    if (other == null || !mounted) return;
    final yes = await attConfirm(context,
        title: 'ئەم دوو تۆمارە هەمان کەسن؟',
        message: '${w.name} — ${_job(w)}\n${other.name} — ${_job(other)}\n\n'
            'مووچەی هەردووکیان بە یەک سکان پێکەوە دەدرێت. بڕی مووچەکان ناگۆڕێت.',
        action: 'بەڵێ، ببەستەوە',
        danger: false);
    if (!yes || !mounted) return;
    await _run(() => SamePerson.link(w.id, other.id), SamePerson.message('ok'));
  }

  Future<void> _unlink() async {
    final yes = await attConfirm(context,
        title: 'جیاکردنەوەی تۆمارەکان؟',
        message: 'هەر تۆمارێک دووبارە باج و مووچەی خۆی دەبێت، و دوو سکانی جیا دەوێت.',
        action: 'جیایان بکەرەوە');
    if (!yes || !mounted) return;
    await _run(() => SamePerson.unlink(widget.worker.id), 'جیاکرانەوە');
  }

  static String _job(AttWorker w) => w.title.isNotEmpty ? w.title : w.jobName;

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const SizedBox.shrink();
    final linked = rows.length > 1;
    return Container(
      key: const Key('same-person'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Color(0x0F0B3D24), blurRadius: 16, offset: Offset(0, 4))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: attGreen.withValues(alpha: .10), borderRadius: BorderRadius.circular(11)),
              child: Icon(Icons.link_rounded, color: attGreen, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('دوو مووچە، یەک کەس', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            linked
                ? 'ئەم کەسە ${rows.length} تۆماری هەیە. بە یەک باج و یەک سکان هەموو مووچەکەی پێکەوە دەدرێت.'
                : 'ئەگەر هەمان کەس تۆمارێکی تری هەیە (بۆ نموونە جادە و کابیسە، یان بەیانیان شۆفێر و ئێواران کرێکار)، '
                    'پێکەوەیان ببەستەوە تا بە یەک سکان هەردوو مووچەکە بدرێت.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5),
          ),
          if (linked) ...[
            const SizedBox(height: 10),
            for (final r in rows) _row(r),
          ],
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            _button(const Key('same-link'), Icons.add_link_rounded, linked ? 'تۆمارێکی تر' : 'بەستنەوە بە تۆمارێکی تر', attGreen, _link),
            if (linked) _button(const Key('same-unlink'), Icons.link_off_rounded, 'جیاکردنەوە', attRed, _unlink),
          ]),
        ]),
      ),
    );
  }

  Widget _row(PersonRecord r) => Padding(
    key: Key('same-row-${r.id}'),
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(children: [
      Icon(r.main ? Icons.star_rounded : Icons.person_outline_rounded, size: 20, color: r.main ? attOrange : AppColors.muted),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.label, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(
            [
              if (r.teamName.isNotEmpty && r.teamName != r.label) r.teamName,
              if (r.main) 'تۆماری سەرەکی',
              if (!r.active) 'ناچالاک',
            ].join(' • '),
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
          ),
        ]),
      ),
      Text(identityNumber(r.id),
          textDirection: TextDirection.ltr, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
    ]),
  );

  Widget _button(Key key, IconData icon, String label, Color color, VoidCallback onTap) => TextButton.icon(
    key: key,
    style: TextButton.styleFrom(
      foregroundColor: color,
      backgroundColor: color.withValues(alpha: .08),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
    ),
    onPressed: _busy ? null : onTap,
    icon: Icon(icon, size: 20),
    label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
  );
}

/// هەڵبژاردنی تۆمارەکەی تر: هەمان ناو لە سەرەوە
class _PersonPicker extends StatefulWidget {
  const _PersonPicker({required this.name, required this.people});

  final String name;
  final List<AttWorker> people;

  @override
  State<_PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<_PersonPicker> {
  String _q = '';

  /// چەند بەشی یەکەمی ناوەکە وەک یەکن (٣ بەش = بە ئەگەری زۆر هەمان کەس)
  late final Map<int, int> _same = {for (final p in widget.people) p.id: _common(widget.name, p.name)};

  static int _common(String a, String b) {
    final x = normName(a).split(' '), y = normName(b).split(' ');
    var n = 0;
    while (n < x.length && n < y.length && x[n] == y[n]) {
      n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final q = latinDigits(normName(_q)); // ژمارەی مۆبایل یان باج بە کیبۆردی کوردیش
    final shown = widget.people
        .where((p) => q.isEmpty || normName(p.name).contains(q) || p.phone.contains(q) || identityNumber(p.id).contains(q))
        .toList()
      ..sort((a, b) => _same[a.id] != _same[b.id] ? _same[b.id]!.compareTo(_same[a.id]!) : a.name.compareTo(b.name));
    return AppWindow(
      title: 'تۆمارەکەی تری هەمان کەس',
      subtitle: widget.name,
      icon: Icons.add_link_rounded,
      body: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const Key('same-search'),
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(hintText: 'گەڕان بە ناو یان ژمارە…', prefixIcon: Icon(Icons.search_rounded), isDense: true),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? attEmptyView(Icons.search_off_rounded, 'هیچ کەسێک نەدۆزرایەوە')
                : ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final p = shown[i];
                      return ListTile(
                        key: Key('same-pick-${p.id}'),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.mint,
                          child: Text(p.name.isEmpty ? '?' : p.name.characters.first,
                              style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
                        ),
                        title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text([
                          _SamePersonCardState._job(p),
                          identityNumber(p.id),
                          if (!p.active) 'ناچالاک',
                        ].join(' • ')),
                        trailing: (_same[p.id] ?? 0) >= 3 ? Text('هەمان ناو', style: TextStyle(color: attGreen, fontWeight: FontWeight.w800)) : null,
                        onTap: () => Navigator.pop(context, p),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
