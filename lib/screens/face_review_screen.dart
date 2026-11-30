// lib/screens/face_review_screen.dart
//
// 🧑‍⚖️ وێنەی سەرەکی:
//   • FaceReviewScreen: ئەدمین/چاودێر وێنە سەرەکییە نوێکان لە تەنیشت وێنەی
//     پرۆفایل (کە ئەدمین خۆی گرتوویەتی) دەبینێت و پەسەند/ڕەتی دەکاتەوە.
//   • showFaceCompare: هەر سێلفییەک لە تەنیشت وێنەی سەرەکی، لەگەڵ دوگمەی
//     «ئەمە ئەو نییە».
import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import 'attendance_widgets.dart';
import 'worker_profile_screen.dart' show showImageViewer;

/// وێنەیەکی چوارگۆشە لە Storage
class _StoredImage extends StatelessWidget {
  const _StoredImage({required this.url, required this.label, this.title = ''});

  final Future<String?>? url;
  final String label;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
        ),
        const SizedBox(height: 4),
        AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ColoredBox(
              color: Colors.grey.withValues(alpha: 0.15),
              child: url == null
                  ? const Center(
                      child: Text('نییە', style: TextStyle(color: Colors.grey)),
                    )
                  : FutureBuilder<String?>(
                      future: url,
                      builder: (context, snap) {
                        final u = snap.data;
                        if (u == null) {
                          return Center(
                            child: snap.connectionState == ConnectionState.waiting
                                ? const CircularProgressIndicator()
                                : const Text('هێشتا نەگەیشتووە', style: TextStyle(color: Colors.grey)),
                          );
                        }
                        return GestureDetector(
                          onTap: () => showImageViewer(context, u, title),
                          child: Image.network(u, fit: BoxFit.cover),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// سێلفییەک لە تەنیشت وێنەی سەرەکی + «ئەمە ئەو نییە»
Future<void> showFaceCompare(
  BuildContext context, {
  required int workerId,
  required String name,
  required String? selfie,
  required String? faceRef,
  bool? liveness,
  String when = '',
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(name),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StoredImage(
                        url: selfie == null ? null : AttendanceService.photoUrl(selfie),
                        label: when.isEmpty ? 'سێلفی' : 'سێلفی $when',
                        title: name,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StoredImage(
                        url: faceRef == null ? null : AttendanceService.docUrl(faceRef),
                        label: 'وێنەی سەرەکی',
                        title: name,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (liveness == false)
                  const Text(
                    '⚠️ پشکنینی زیندوویی نەکرا (کامێرای ئاسایی بەکارهات)',
                    style: TextStyle(color: attOrange, fontWeight: FontWeight.w700),
                  ),
                if (liveness == true)
                  const Text(
                    '✅ زیندوویی پشکنرا (چاوتروکاندن و سووڕاندنی سەر)',
                    style: TextStyle(color: attGreen, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: attRed),
            onPressed: () async {
              final note = await promptText(
                ctx,
                title: 'ئەمە $name نییە؟',
                hint: 'تێبینی (ئارەزوومەندانە)',
                action: 'نیشانەکردن',
              );
              if (note == null) return;
              try {
                final r = await AttendanceService.flagFace(workerId, selfie, note: note);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  attSnack(context, r == 'ok' ? 'ئاگادارییەک تۆمار کرا' : AttendanceService.message(r), ok: r == 'ok');
                }
              } catch (e) {
                if (ctx.mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
              }
            },
            icon: const Icon(Icons.person_off_rounded),
            label: const Text('ئەمە ئەو نییە'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('هەمان کەسە')),
        ],
      ),
    ),
  );
}

/// 👥 پشکنینی هاوکات: هەردوو کەسەکە لە تەنیشت یەک — سێلفی و وێنەی سەرەکیی هەر یەکێکیان.
/// ئەگەر هەمان ڕووخسار لە هەردوو سێلفییەکەدا بێت، یەک کەس هەردوو مۆبایلەکەی هەڵگرتووە.
Future<void> showPairCompare(BuildContext context, List<PairCheck> pair) {
  String statusText(PairCheck p) => switch (p.status) {
    'answered' => '✅ لە کاتی خۆیدا وەڵامی دایەوە',
    'late' => '⏰ درەنگ وەڵامی دایەوە',
    'missed' => '❌ وەڵامی نەدایەوە',
    'no_response' => '❌ مۆبایلەکە پشکنینەکەی وەرنەگرت',
    _ => '⏳ چاوەڕوان',
  };
  return showDialog<void>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text('👥 ${pair.first.minutes} خولەک پێکەوە بوون'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ئەگەر هەمان ڕووخسار لە هەردوو سێلفییەکەدا بێت، یەک کەس هەردوو مۆبایلەکەی هەڵگرتووە.',
                  style: TextStyle(fontSize: 12.5),
                ),
                for (final p in pair) ...[
                  const Divider(),
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  Text(statusText(p), style: const TextStyle(fontSize: 12.5)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _StoredImage(
                          url: p.photo == null ? null : AttendanceService.photoUrl(p.photo!),
                          label: p.answeredAt == null ? 'سێلفی' : 'سێلفی ${attTime(p.answeredAt!)}',
                          title: p.name,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StoredImage(
                          url: p.faceRef == null ? null : AttendanceService.docUrl(p.faceRef!),
                          label: 'وێنەی سەرەکی',
                          title: p.name,
                        ),
                      ),
                    ],
                  ),
                  if (p.photo != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: attRed),
                        onPressed: () async {
                          try {
                            final r = await AttendanceService.flagFace(
                              p.workerId,
                              p.photo,
                              note: 'پشکنینی هاوکات — ${pair.map((x) => x.name).join(' و ')}',
                            );
                            if (ctx.mounted) {
                              attSnack(
                                context,
                                r == 'ok' ? 'ئاگادارییەک تۆمار کرا' : AttendanceService.message(r),
                                ok: r == 'ok',
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) attSnack(context, friendlyError(e), ok: false);
                          }
                        },
                        icon: const Icon(Icons.person_off_rounded),
                        label: Text('ئەمە ${p.name} نییە'),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('داخستن'))],
      ),
    ),
  );
}

class FaceReviewScreen extends StatefulWidget {
  const FaceReviewScreen({super.key, this.teams = const []});

  final List<AttTeam> teams;

  @override
  State<FaceReviewScreen> createState() => _FaceReviewScreenState();
}

class _FaceReviewScreenState extends State<FaceReviewScreen> {
  List<PendingFace>? _items;
  bool _error = false;

  /// false: چاوەڕێی پەسەندکردن، true: هەموو ئەوانەی خۆیان ناساندووە
  bool _all = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final items = _all ? await AttendanceService.allFaces() : await AttendanceService.pendingFaces();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ pending faces: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _decide(PendingFace f, bool approve) async {
    try {
      final r = await AttendanceService.reviewFaceRef(f.workerId, approve);
      if (!mounted) return;
      attSnack(
        context,
        r == 'ok' ? (approve ? 'پەسەندکرا ✅' : 'ڕەتکرایەوە؛ کرێکار دووبارە وێنە دەگرێت') : AttendanceService.message(r),
        ok: r == 'ok',
      );
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: const Text('وێنەی سەرەکی (خۆناساندن)', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const Text(
                'وێنە نوێیەکە لەگەڵ وێنەی پرۆفایل (یان کارتی نیشتمانی لە پرۆفایلەکەی) بەراورد بکە. '
                'تەنها کاتێک پەسەندی بکە کە دڵنیایت هەمان کەسە و وێنەکە ڕوونە.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('چاوەڕێی پەسەندکردن'),
                    icon: Icon(Icons.hourglass_top_rounded),
                  ),
                  ButtonSegment(value: true, label: Text('هەموو'), icon: Icon(Icons.people_alt_rounded)),
                ],
                selected: {_all},
                onSelectionChanged: (v) {
                  setState(() {
                    _all = v.first;
                    _items = null;
                  });
                  _load();
                },
              ),
              if (_all && items != null && items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '${items.length} کەس خۆیان ناساندووە • '
                    '${items.where((f) => f.status == 'approved').length} پەسەندکراو • '
                    '${items.where((f) => f.status == 'pending').length} چاوەڕێ',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              const SizedBox(height: 10),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (items == null)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (items.isEmpty)
                attEmptyView(
                  Icons.verified_user_rounded,
                  _all ? 'هێشتا هیچ کەسێک وێنەی سەرەکی نەناردووە' : 'هیچ وێنەیەک چاوەڕێی پەسەندکردن نییە',
                )
              else
                for (final f in items)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                              ),
                              _statusChip(f.status),
                            ],
                          ),
                          Text(
                            [
                              widget.teams.where((t) => t.key == f.team).map((t) => t.name).firstOrNull ?? f.team,
                              if (f.submittedAt != null)
                                '${AttendanceService.ymd(f.submittedAt!)} ${attClock(f.submittedAt!)}',
                            ].join(' • '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _StoredImage(
                                  url: AttendanceService.docUrl(f.faceRef),
                                  label: 'وێنەی سێلفی',
                                  title: f.name,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _StoredImage(
                                  url: f.photo == null ? null : AttendanceService.docUrl(f.photo!),
                                  label: 'وێنەی پرۆفایل',
                                  title: f.name,
                                ),
                              ),
                            ],
                          ),
                          if (f.reviewedBy != null && f.status != 'pending')
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'بڕیار: ${f.reviewedBy}',
                                style: const TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ),
                          if (f.status != 'approved') ...[
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  style: TextButton.styleFrom(foregroundColor: attRed),
                                  onPressed: () => _decide(f, false),
                                  child: const Text('ڕەتکردنەوە'),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: attGreen),
                                  onPressed: () => _decide(f, true),
                                  child: const Text('پەسەندکردن'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// دۆخی وێنەی سەرەکی بە ڕەنگ
Widget _statusChip(String status) {
  final (label, color) = switch (status) {
    'approved' => ('پەسەندکراو', attGreen),
    'rejected' => ('ڕەتکراوە', attRed),
    'none' => ('وێنەی نوێ داواکراوە', Colors.orange.shade800),
    _ => ('چاوەڕێ', Colors.blueGrey),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
    child: Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
    ),
  );
}
