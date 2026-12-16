// lib/screens/admin/app_errors_screen.dart
//
// 🐞 هەڵەکانی ئەپ: ئەو هەڵانەی لەسەر مۆبایلی کرێکار و چاودێران ڕوویانداوە (تەنها ئەدمین).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/error_reporter.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';

class AppErrorsScreen extends StatefulWidget {
  const AppErrorsScreen({super.key, this.preview});

  final List<AppError>? preview;

  @override
  State<AppErrorsScreen> createState() => _AppErrorsScreenState();
}

class _AppErrorsScreenState extends State<AppErrorsScreen> {
  List<AppError>? _list;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.preview != null) {
      setState(() => _list = widget.preview);
      return;
    }
    try {
      final l = await AppError.list();
      if (mounted) {
        setState(() {
          _list = l;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _clear() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('پاککردنەوە؟'),
          content: const Text('هەموو هەڵە تۆمارکراوەکان دەسڕدرێنەوە.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('پاکی بکەرەوە')),
          ],
        ),
      ),
    );
    if (yes != true) return;
    try {
      await AppError.clear();
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  String _when(DateTime t) => '${t.year}/${t.month}/${t.day} ${attTime(t)}';

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.wash,
        appBar: AppBar(
          backgroundColor: AppColors.brandDeep,
          foregroundColor: Colors.white,
          title: const Text('هەڵەکانی ئەپ', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if ((list ?? const []).isNotEmpty)
              IconButton(tooltip: 'پاککردنەوە', onPressed: _clear, icon: const Icon(Icons.delete_sweep_rounded)),
          ],
        ),
        body: WideBody(maxWidth: 980, child: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : list == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
                      child: const Text(
                        'ئەگەر ئەپەکە لەسەر مۆبایلی کەسێک هەڵە بدات، لێرە دەردەکەوێت. '
                        'دەستی لێبدە و وردەکارییەکەی کۆپی بکە و بۆ پەرەپێدەری بنێرە. '
                        'هەڵەکانی ئینتەرنێت تۆمار ناکرێن.',
                        style: TextStyle(height: 1.6),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (list.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(40),
                        child: Column(
                          children: [
                            Icon(Icons.verified_rounded, size: 48, color: AppColors.brand),
                            SizedBox(height: 10),
                            Text('هیچ هەڵەیەک نییە', style: TextStyle(fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    for (final e in list)
                      Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          side: BorderSide(color: AppColors.line),
                        ),
                        child: ExpansionTile(
                          shape: const Border(),
                          leading: CircleAvatar(
                            backgroundColor: attRed.withValues(alpha: .1),
                            child: Text(
                              '${e.count}',
                              style: const TextStyle(color: attRed, fontWeight: FontWeight.w900),
                            ),
                          ),
                          title: Text(
                            e.message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            [
                              if (e.who.isNotEmpty) e.who,
                              if (e.platform.isNotEmpty) e.platform,
                              if (e.version.isNotEmpty) 'وەشان ${e.version}',
                              _when(e.lastAt),
                            ].join('  •  '),
                            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                          children: [
                            SelectableText(
                              '${e.message}\n\n${e.stack}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: AppText.xs),
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton.icon(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: '${e.message}\n\n${e.stack}'));
                                  attSnack(context, 'کۆپی کرا');
                                },
                                icon: const Icon(Icons.copy_rounded),
                                label: const Text('کۆپی'),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              )),
      ),
    );
  }
}
