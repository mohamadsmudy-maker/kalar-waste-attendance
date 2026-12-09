// lib/screens/remove_request_sheet.dart
//
// 🚪 چاودێر: داوای لابردنی کرێکارێک لە لیست ← ئەدمین بڕیار دەدات.
// پەنجەرەیەکی خوارەوە: هۆکاری ئامادە، تێبینی، ناردن لە ناو خۆیدا (بێ داخستنی خۆکار)،
// و هەڵەکان لە ناو پەنجەرەکەدا نیشان دەدرێن.

import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import 'attendance_widgets.dart';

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
  final r = await showModalBottomSheet<bool>(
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

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_sending,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Material(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: scheme.outlineVariant,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _header(scheme),
                      const SizedBox(height: 16),
                      _infoBox(),
                      const SizedBox(height: 20),
                      Text(
                        'هۆکار',
                        style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurface),
                      ),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, children: [for (final r in removeReasons) _chip(r, scheme)]),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _note,
                        enabled: !_sending,
                        maxLength: 300,
                        minLines: 2,
                        maxLines: 4,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: _other ? 'هۆکارەکە بنووسە' : 'تێبینی (ئارەزوومەندانە)',
                          counterText: '',
                          hintText: _other
                              ? 'بۆ نموونە: کاری لە شوێنێکی تر دۆزیوەتەوە'
                              : 'هەر زانیارییەکی زیاتر بۆ ئەدمین',
                          filled: true,
                          fillColor: scheme.surfaceContainerHighest.withValues(alpha: .45),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      if (_error != null) ...[const SizedBox(height: 4), _errorBox(_error!)],
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          key: const Key('remove-send'),
                          style: FilledButton.styleFrom(
                            backgroundColor: attRed,
                            disabledBackgroundColor: attRed.withValues(alpha: .35),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          onPressed: _ready && !_sending ? _submit : null,
                          child: _sending
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                                )
                              : const Text(
                                  'ناردنی داواکاری بۆ ئەدمین',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: _sending ? null : () => Navigator.of(context).pop(false),
                        child: const Text('پاشگەزبوونەوە'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(ColorScheme scheme) => Row(
    children: [
      Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: attRed.withValues(alpha: .10), shape: BoxShape.circle),
        child: const Icon(Icons.person_remove_alt_1_rounded, color: attRed, size: 26),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('داوای لابردن', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
            const SizedBox(height: 2),
            Text(
              widget.workerName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: scheme.onSurface),
            ),
            if (widget.subtitle.isNotEmpty)
              Text(widget.subtitle, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5)),
          ],
        ),
      ),
    ],
  );

  Widget _infoBox() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: attBlue.withValues(alpha: .07), borderRadius: BorderRadius.circular(14)),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 19, color: attBlue),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            'کرێکارەکە ڕاستەوخۆ لانابرێت. داواکارییەکە دەچێت بۆ ئەدمین، و تا پەسەندی نەکات لە لیستەکەتدا دەمێنێتەوە.',
            style: TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
      ],
    ),
  );

  Widget _chip(String r, ColorScheme scheme) {
    final on = _reason == r;
    return ChoiceChip(
      label: Text(r),
      selected: on,
      showCheckmark: false,
      onSelected: _sending ? null : (_) => setState(() => _reason = r),
      selectedColor: attRed.withValues(alpha: .12),
      side: BorderSide(color: on ? attRed : scheme.outlineVariant),
      labelStyle: TextStyle(color: on ? attRed : scheme.onSurface, fontWeight: on ? FontWeight.w700 : FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
  }

  Widget _errorBox(String msg) => Container(
    key: const Key('remove-error'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: attRed.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(14),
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
