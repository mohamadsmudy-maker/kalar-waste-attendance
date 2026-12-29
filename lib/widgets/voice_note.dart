// lib/widgets/voice_note.dart
//
// 🎙 تۆمارکردن و لێدانی دەنگ (سکاڵای کارمەندان).
//   • VoiceRecordField: دوگمەیەک بۆ تۆمارکردن (زۆرترین ٢ خولەک)، پاشان سڕینەوە یان دووبارە تۆمارکردن.
//   • VoicePlayButton: لێدانی دەنگێک لە بەستەرێکەوە (بۆ سەرپەرشتیار).
// پلەگینەکان تەنها کاتێک دروست دەکرێن کە دوگمەکە دادەگیرێت (تاقیکردنەوەکان پێویستیان پێی نییە).
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../screens/attendance_widgets.dart';
import '../services/staff_complaint_service.dart' show VoiceClip;
import '../theme.dart';

String voiceTime(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

class VoiceRecordField extends StatefulWidget {
  const VoiceRecordField({super.key, required this.value, required this.onChanged, this.maxSeconds = 120});

  final VoiceClip? value;
  final ValueChanged<VoiceClip?> onChanged;
  final int maxSeconds;

  @override
  State<VoiceRecordField> createState() => _VoiceRecordFieldState();
}

class _VoiceRecordFieldState extends State<VoiceRecordField> {
  AudioRecorder? _rec;
  Timer? _tick;
  int _secs = 0;
  bool _recording = false;
  bool _busy = false;

  @override
  void dispose() {
    _tick?.cancel();
    final r = _rec;
    if (r != null) {
      unawaited(() async {
        try {
          if (await r.isRecording()) await r.cancel();
        } catch (_) {}
        await r.dispose();
      }());
    }
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      final r = _rec ??= AudioRecorder();
      if (!await r.hasPermission()) {
        if (mounted) attSnack(context, 'ڕێگە بە مایکرۆفۆن بدە تا دەنگ تۆمار بکرێت', ok: false);
        return;
      }
      // وێب: wav (هەموو وێبگەڕێک)؛ ئەوانی تر: m4a ی بچووک
      final config = kIsWeb
          ? const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1)
          : const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1);
      final path = kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await r.start(config, path: path);
      _secs = 0;
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _secs++);
        if (_secs >= widget.maxSeconds) _stop();
      });
      if (mounted) setState(() => _recording = true);
    } catch (e) {
      debugPrint('⚠️ voice start: $e');
      if (mounted) attSnack(context, 'تۆمارکردنی دەنگ دەستی پێ نەکرد', ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    _tick?.cancel();
    if (!_recording) return;
    setState(() {
      _recording = false;
      _busy = true;
    });
    try {
      final path = await _rec?.stop();
      if (path == null || path.isEmpty) return;
      final bytes = await XFile(path).readAsBytes();
      if (bytes.isEmpty) return;
      widget.onChanged(kIsWeb
          ? VoiceClip(bytes, _secs, ext: 'wav', mime: 'audio/wav')
          : VoiceClip(bytes, _secs));
    } catch (e) {
      debugPrint('⚠️ voice stop: $e');
      if (mounted) attSnack(context, 'دەنگەکە هەڵنەگیرا', ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    if (_recording) {
      return _box(
        AppColors.fill(attRed),
        [
          const Icon(Icons.fiber_manual_record_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text('تۆمار دەکرێت… ${voiceTime(_secs)} / ${voiceTime(widget.maxSeconds)}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          FilledButton.icon(
            key: const Key('voice-stop'),
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: attRed),
            onPressed: _stop,
            icon: const Icon(Icons.stop_rounded),
            label: const Text('وەستان'),
          ),
        ],
      );
    }
    if (v != null) {
      return _box(
        AppColors.soft(attGreen),
        [
          Icon(Icons.graphic_eq_rounded, color: attGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Text('دەنگ تۆمار کرا • ${voiceTime(v.seconds)}',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          TextButton(key: const Key('voice-again'), onPressed: _busy ? null : _start, child: const Text('دووبارە')),
          IconButton(
            key: const Key('voice-remove'),
            tooltip: 'سڕینەوەی دەنگ',
            onPressed: () => widget.onChanged(null),
            icon: Icon(Icons.delete_outline_rounded, color: attRed),
          ),
        ],
      );
    }
    final c = attRed;
    return Material(
      color: c.withValues(alpha: .06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: c.withValues(alpha: .22)),
      ),
      child: InkWell(
        key: const Key('voice-record'),
        onTap: _busy ? null : _start,
        customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: c.withValues(alpha: .14), shape: BoxShape.circle),
              child: Icon(Icons.mic_rounded, color: AppColors.fg(c), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('تۆمارکردنی دەنگ', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(c))),
                Text('دەستی لێبدە و قسە بکە • تا ${widget.maxSeconds ~/ 60} خولەک',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _box(Color bg, List<Widget> children) => Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(children: children),
      );
}

/// ▶️ لێدانی دەنگێک: [url] کاتێک داوا دەکرێت (بەستەری کاتی)
class VoicePlayButton extends StatefulWidget {
  const VoicePlayButton({super.key, required this.url, this.seconds});

  final Future<String> Function() url;
  final int? seconds;

  @override
  State<VoicePlayButton> createState() => _VoicePlayButtonState();
}

class _VoicePlayButtonState extends State<VoicePlayButton> {
  AudioPlayer? _p;
  StreamSubscription<PlayerState>? _state;
  StreamSubscription<Duration>? _pos;
  bool _playing = false;
  bool _loading = false;
  int _at = 0;

  @override
  void dispose() {
    _state?.cancel();
    _pos?.cancel();
    final p = _p;
    if (p != null) unawaited(p.dispose());
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (_playing) {
        await _p?.pause();
        return;
      }
      var p = _p;
      if (p == null) {
        setState(() => _loading = true);
        p = _p = AudioPlayer();
        _state = p.onPlayerStateChanged.listen((s) {
          if (mounted) setState(() => _playing = s == PlayerState.playing);
        });
        _pos = p.onPositionChanged.listen((d) {
          if (mounted) setState(() => _at = d.inSeconds);
        });
        p.onPlayerComplete.listen((_) {
          if (mounted) setState(() => _at = 0);
        });
        await p.setSource(UrlSource(await widget.url()));
      }
      await p.resume();
    } catch (e) {
      debugPrint('⚠️ voice play: $e');
      if (mounted) attSnack(context, 'دەنگەکە لێ نەدرا', ok: false);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.seconds;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 2, 12, 2),
      decoration: BoxDecoration(color: AppColors.soft(AppColors.brand), borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          key: const Key('voice-play'),
          tooltip: _playing ? 'وەستان' : 'گوێگرتن',
          onPressed: _loading ? null : _toggle,
          icon: _loading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: AppColors.brand),
        ),
        Icon(Icons.graphic_eq_rounded, size: 18, color: AppColors.brand),
        const SizedBox(width: 6),
        Text(
          _playing || _at > 0 ? '${voiceTime(_at)}${total == null ? '' : ' / ${voiceTime(total)}'}' : 'دەنگ${total == null ? '' : ' • ${voiceTime(total)}'}',
          style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.brand),
        ),
      ]),
    );
  }
}
