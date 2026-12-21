/// 📴 نووسراوێکی بچووک لە خوارەوەی شاشە کاتێک ئینتەرنێت نییە یان ناردنێک چاوەڕوانە.
///   • درەختەکە هەمیشە `Column` ـە، بۆیە Navigator هەرگیز لە شوێنی خۆی دەرناچێت.
///   • کاتێک شریتەکە دیارە، بۆشایی خوارەوەی سیستەم لە ناوەڕۆک لادەبرێت (شریتەکە SafeArea ی خۆی هەیە).
///   • کاتی کیبۆرد دەشاردرێتەوە، تا Scaffold ـی ناوەوە بە بەرزی شریتەکە زیاتر بەرز نەبێتەوە.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.child});

  final Widget child;

  /// یەکجار دروست دەکرێت، نەک لە هەر build ێک (کە بە جووڵەی کیبۆرد دووبارە دەبێتەوە)
  static final Listenable _sources =
      Listenable.merge([OfflineCache.offline, OfflineQueue.pending, Outbox.pending, Outbox.failed]);

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return ListenableBuilder(
      listenable: _sources,
      builder: (context, _) {
        final off = OfflineCache.offline.value;
        final queued = OfflineQueue.pending.value;
        final waiting = Outbox.pending.value;
        final failed = Outbox.failed.value.length;
        final show = !keyboardOpen && (off || queued > 0 || waiting > 0 || failed > 0);
        return Column(
          children: [
            Expanded(child: MediaQuery.removePadding(context: context, removeBottom: show, child: child)),
            if (show) _OfflineBar(off: off, queued: queued, waiting: waiting, failed: failed),
          ],
        );
      },
    );
  }
}

class _OfflineBar extends StatelessWidget {
  const _OfflineBar({required this.off, required this.queued, required this.waiting, required this.failed});

  final bool off;
  final int queued, waiting, failed;

  @override
  Widget build(BuildContext context) {
    final at = OfflineCache.savedAt;
    final text = [
      if (off)
        '📴 ئینتەرنێت نییە — دوایین زانیاریی هەڵگیراو'
            '${at == null ? '' : ' (${attTime(at)} ${at.day}/${at.month})'}',
      if (queued > 0) '⏳ $queued ناردنی ئامادەنەبوون چاوەڕوانی ئینتەرنێتە',
      if (waiting > 0) '📤 $waiting کار هەڵگیراوە و کاتێک ئینتەرنێت هات دەنێردرێت',
      if (failed > 0) '⚠️ $failed کار ڕەتکرایەوە — دەستی لێبدە',
    ].join('  •  ');
    final tappable = waiting > 0 || failed > 0;
    return Semantics(
      liveRegion: true,
      button: tappable,
      child: Material(
        color: failed > 0 ? const Color(0xFFB3261E) : const Color(0xFF8A4B12),
        child: InkWell(
          onTap: tappable ? _showOutbox : null,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                text,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
