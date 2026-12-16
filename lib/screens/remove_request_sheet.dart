// lib/screens/remove_request_sheet.dart
//
// 🚪 چاودێر: داوای لابردنی کرێکارێک لە لیست ← ئەدمین بڕیار دەدات.
// پەنجەرەیەکی خوارەوە: هۆکاری ئامادە، تێبینی، ناردن لە ناو خۆیدا (بێ داخستنی خۆکار)،
// و هەڵەکان لە ناو پەنجەرەکەدا نیشان دەدرێن.

import '../theme.dart';
import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import 'attendance_widgets.dart';
import '../widgets/app_sheet.dart';

typedef RemoveSender = Future<String> Function(String reason);

/// هۆکارە ئامادەکان
const removeReasons = ['وازی هێناوە', 'گواستراوەتەوە', 'بەردەوام نایەت', 'نەخۆشی درێژخایەن', 'هی تر'];

/// true ئەگەر داواکارییەکە نێردرا (یان پێشتر نێردرابوو)
Future<bool> showRemoveRequestSheet(
  BuildContext context, {
  required String workerName,
  String subtitle = '',
  required RemoveSender send,
}) async {
  final r = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => RemoveRequestSheet(workerName: workerName, subtitle: subtitle, send: send),
  );
  return r == true;
}

class RemoveRequestSheet extends StatefulWidget {
  const RemoveRequestSheet({super.key, required this.workerName, this.subtitle = '', required this.send});

  final String workerName;
  final String subtitle;
  final RemoveSender send;

  @override
  State<RemoveRequestSheet> createState() => _RemoveRequestSheetState();
}

class _RemoveRequestSheetState extends State<RemoveRequestSheet> {
  final _note = TextEditingController();
  String? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _other => _reason == 'هی تر';

  bool get _ready => _reason != null && (!_other || _note.text.trim().length >= 3);

  String get _fullReason {
    final n = _note.text.trim();
    if (_other) return n;
    return n.isEmpty ? _reason! : '${_reason!}: $n';
  }

  Future<void> _submit() async {
    if (!_ready || _sending) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    String r;
    try {
      r = await widget.send(_fullReason);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = friendlyError(e, 'نەنێردرا، پەیوەندی ئینتەرنێت بپشکنە و دووبارە هەوڵ بدەرەوە');
      });
      return;
    }
    if (!mounted) return;
    if (r == 'ok' || r == 'duplicate') {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _sending = false;
      _error = AttendanceService.message(r);
    });
  }

  static Color get _line => AppColors.line;
  static Color get _soft => AppColors.wash;
  static const _icons = {
    'وازی هێناوە': Icons.logout_rounded,
    'گواستراوەتەوە': Icons.swap_horiz_rounded,
    'بەردەوام نایەت': Icons.event_busy_rounded,
    'نەخۆشی درێژخایەن': Icons.healing_rounded,
    'هی تر': Icons.edit_note_rounded,
  };

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
      );

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final initials = widget.workerName.trim().isEmpty ? '?' : widget.workerName.trim().characters.first;
    return PopScope(
      canPop: !_sending,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              constraints: BoxConstraints(maxWidth: 600, maxHeight: MediaQuery.sizeOf(context).height * .94),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10),
                    width: 42,
                    height: 5,
                    decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                // ── سەرپەڕە ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 10, 4),
                  child: Row(children: [
                    Stack(clipBehavior: Clip.none, children: [
                      Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: attRed.withValues(alpha: .12), shape: BoxShape.circle),
                        child: Text(initials,
                            style: const TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: attRed)),
                      ),
                      Positioned(
                        bottom: -2,
                        right: -2,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(color: attRed, shape: BoxShape.circle),
                          child: const Icon(Icons.remove_rounded, size: 12, color: Colors.white),
                        ),
                      ),
                    ]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.workerName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                        Text(widget.subtitle.isEmpty ? 'داوای لابردن' : 'داوای لابردن • ${widget.subtitle}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: attRed, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'داخستن',
                      onPressed: _sending ? null : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
                // ── ناوەڕۆک ──
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _infoBox(),
                      _label('هۆکار'),
                      LayoutBuilder(builder: (context, c) {
                        final w = (c.maxWidth - 8) / 2;
                        return Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final r in removeReasons) SizedBox(width: r == 'هی تر' ? c.maxWidth : w, child: _tile(r)),
                        ]);
                      }),
                      _label(_other ? 'هۆکارەکە' : 'تێبینی'),
                      TextField(
                        controller: _note,
                        enabled: !_sending,
                        maxLength: 300,
                        minLines: 2,
                        maxLines: 4,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: _other ? 'هۆکارەکە بنووسە (پێویستە)' : 'تێبینی (ئارەزوومەندانە)',
                          counterText: '',
                          hintText: _other
                              ? 'بۆ نموونە: کاری لە شوێنێکی تر دۆزیوەتەوە'
                              : 'هەر زانیارییەکی زیاتر بۆ ئەدمین',
                          alignLabelWithHint: true,
                          filled: true,
                          fillColor: _soft,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                        ),
                      ),
                      if (_error != null) ...[const SizedBox(height: 10), _errorBox(_error!)],
                    ]),
                  ),
                ),
                // ── دوگمە ──
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.wash))),
                  child: SafeArea(
                    top: false,
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (!_ready && !_sending)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            _reason == null ? 'هۆکارێک هەڵبژێرە' : 'هۆکارەکە بنووسە',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700),
                          ),
                        ),
                      SizedBox(
                        height: 54,
                        child: FilledButton.icon(
                          key: const Key('remove-send'),
                          style: FilledButton.styleFrom(
                            backgroundColor: attRed,
                            disabledBackgroundColor: AppColors.line,
                            disabledForegroundColor: AppColors.muted,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                          ),
                          onPressed: _ready && !_sending ? _submit : null,
                          icon: _sending
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                                )
                              : const Icon(Icons.send_rounded),
                          label: const Text('ناردنی داواکاری بۆ ئەدمین',
                              style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoBox() => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: attBlue.withValues(alpha: .08), borderRadius: BorderRadius.circular(AppRadius.md)),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 18, color: attBlue),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            'کرێکارەکە ڕاستەوخۆ لانابرێت. داواکارییەکە دەچێت بۆ ئەدمین، و تا پەسەندی نەکات لە لیستەکەتدا دەمێنێتەوە.',
            style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, height: 1.5),
          ),
        ),
      ],
    ),
  );

  /// هۆکار: کارتێک بە ئایکۆن
  Widget _tile(String r) {
    final on = _reason == r;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: on ? attRed.withValues(alpha: .07) : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: on ? attRed : _line, width: on ? 1.6 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: _sending ? null : () => setState(() => _reason = r),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: on ? attRed : _soft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(_icons[r] ?? Icons.label_rounded, size: 18, color: on ? Colors.white : AppColors.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(r,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: on ? FontWeight.w900 : FontWeight.w700, fontSize: AppText.md,
                        color: on ? attRed : AppColors.ink)),
              ),
              if (on) const Icon(Icons.check_circle_rounded, size: 18, color: attRed),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _errorBox(String msg) => Container(
    key: const Key('remove-error'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: attRed.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: attRed.withValues(alpha: .35)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, color: attRed, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            msg,
            style: const TextStyle(color: attRed, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
