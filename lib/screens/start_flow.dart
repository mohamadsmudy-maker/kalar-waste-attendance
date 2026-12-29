// lib/screens/start_flow.dart
//
// 🤝 دەستپێکردنی کار بۆ کەسێکی تر، لە مۆبایلی چاودێر یان شۆفێرەوە: پرسیار ← شوێن ← وێنە ← ناردن.
// هەمان ڕێگا لە لیستی چاودێر و لە پەڕەی کاری شۆفێردا بەکار دێت. یاساکان لای سێرڤەرن ([StartFor]).
// هەروەها ئەو پەیامانەی کە دەستپێکردنی خۆیشی هەیانە: لۆکەیشنی کوژاوە و GPSی ساختە.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/attendance_point_service.dart';
import '../services/duty_service.dart' show DutyStartResult;
import '../services/features.dart';
import '../services/photo_shrink.dart';
import '../services/server_clock.dart';
import '../services/start_for.dart';
import '../services/start_ready.dart';
import '../theme.dart';
import '../widgets/att_alert.dart';
import 'attendance_widgets.dart';
import 'face_capture_screen.dart';

/// مۆبایلەکە ئامادە نییە: چی بکرێت، و ڕێکخستنەکەی دەکرێتەوە
Future<void> startPhoneProblem(BuildContext context, DutyStartResult r) async {
  switch (r) {
    case DutyStartResult.gpsOff:
      attSnack(context, 'GPS (Location) ی مۆبایلەکەت هەڵبکە', ok: false);
      await Geolocator.openLocationSettings();
    case DutyStartResult.denied:
      attSnack(context, 'بۆ دەستپێکردنی کار دەبێت ڕێگە بە شوێن بدەیت', ok: false);
    case DutyStartResult.deniedForever:
      attSnack(context, 'لە ڕێکخستنی مۆبایل ڕێگە بە شوێن بدە (Location ← Allow)', ok: false);
      await Geolocator.openAppSettings();
    default:
      break;
  }
}

/// GPSی ساختە. [reported]: هەوڵەکە بۆ سەرپەرشتیار نێردراوە (تەنها دەستپێکردنی خۆی)
Future<void> showMockLocation(BuildContext context, {bool reported = false}) => showDialog<void>(
      context: context,
      builder: (c) => AttAlert(
        icon: Icon(Icons.gps_off_rounded, color: AppColors.fg(attRed), size: 40),
        title: const Text('GPSی ساختە دۆزرایەوە'),
        content: Text('بەرنامەیەکی گۆڕینی شوێن (Fake GPS) لە مۆبایلەکەتدا کار دەکات. '
            'بیکوژێنەوە یان بیسڕەوە، پاشان دووبارە هەوڵ بدەوە.'
            '${reported ? '\n\nئەم هەوڵە بۆ سەرپەرشتیار دەردەکەوێت.' : ''}'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('باشە'))],
      ),
    );

/// بۆ تاقیکردنەوە: لەبری کامێرا و GPS
@visibleForTesting
Future<Uint8List?> Function()? debugStartPhoto;
@visibleForTesting
Future<Position?> Function()? debugStartPlace;

Future<Uint8List?> _photo() async {
  final path = await capturePerson();
  return path == null ? null : shrinkSelfie(await File(path).readAsBytes());
}

/// پەنجەرەی چاوەڕوانی (بە دەستلێدان دانایەخرێت)
DialogRoute<void> _waitWindow(BuildContext context, NavigatorState nav, String name) => DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      themes: InheritedTheme.capture(from: context, to: nav.context),
      builder: (_) => PopScope(
        canPop: false,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            icon: const Icon(Icons.how_to_reg_rounded, size: 36),
            title: Text(name),
            content: const Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)),
              SizedBox(width: 14),
              Flexible(child: Text('شوێن دەدۆزرێتەوە و دەنێردرێت…')),
            ]),
          ),
        ),
      ),
    );

/// وێنەیەک زیاتر لەمە بخایەنێت، کاتی وێنەکە دەژمێردرێت نەک کاتی دەستلێدان (با کەس پێشوەختە دەستی پێ نەکات)
const _photoGrace = Duration(minutes: 3);

/// ← کۆدی وەڵام ([StartFor.message]) و ساتی دەستپێکردن؛ null = نەنێردرا. پەیامەکە لێرە پیشان دەدرێت.
Future<({String code, DateTime at})?> startForPerson(BuildContext context, StartPerson person) async {
  bool closed(DateTime at) {
    if (!person.closed(at)) return false;
    attSnack(context, '${person.name}: ${StartFor.message('late')}', ok: false);
    return true;
  }

  if (closed(ServerClock.now())) return null;
  final f = FeatureService.current.value, selfie = f.checkinSelfie;
  final go = await attConfirm(
    context,
    title: 'دەستپێکردنی کار بۆ ${person.name}؟',
    message: selfie
        ? 'وێنەیەکی ڕووخساری بگرە. کات و شوێنی ئێستا و ناوی تۆش لەگەڵیدا تۆمار دەکرێن.'
        : 'کات و شوێنی ئێستا و ناوی تۆ تۆمار دەکرێن.',
    action: selfie ? 'وێنەگرتن' : 'دەستپێکردن',
    danger: false,
  );
  if (!go || !context.mounted) return null;
  final phone = await StartReady.ensure(context);
  if (!context.mounted) return null;
  if (phone != null) {
    await startPhoneProblem(context, phone);
    return null;
  }
  var at = ServerClock.now();
  if (closed(at)) return null;
  Uint8List? photo;
  if (selfie) {
    try {
      photo = await (debugStartPhoto ?? _photo)();
    } catch (e) {
      debugPrint('⚠️ start photo: $e');
    }
    if (!context.mounted) return null;
    if (photo == null) {
      attSnack(context, StartFor.message('no_photo')!, ok: false);
      return null;
    }
    final now = ServerClock.now();
    if (now.difference(at) > _photoGrace) at = now;
    if (closed(at)) return null;
  }

  // دۆزینەوەی شوێن و ناردن تا چەند چرکەیەک دەخایەنێت: با دوو جار دەستی لێ نەدرێت
  final nav = Navigator.of(context, rootNavigator: true), wait = _waitWindow(context, nav, person.name);
  unawaited(nav.push(wait));
  String? code;
  Object? error;
  try {
    final pos = await (debugStartPlace ?? AttendancePointService.here)();
    if (pos != null && pos.isMocked && f.blockMockLocation) {
      code = 'mock';
    } else {
      code = await StartFor.send(
        person: person,
        at: at,
        trusted: ServerClock.trusted,
        photo: photo,
        lat: pos?.latitude,
        lng: pos?.longitude,
        accuracy: pos?.accuracy,
        mocked: pos?.isMocked ?? false,
      );
    }
  } catch (e) {
    debugPrint('⚠️ start for: $e');
    error = e;
  }
  if (wait.isActive) nav.removeRoute(wait);
  if (!context.mounted) return code == null || code == 'mock' ? null : (code: code, at: at);
  if (code == 'mock') {
    await showMockLocation(context);
    return null;
  }
  if (code == null) {
    attSnack(context, friendlyError(error!), ok: false);
    return null;
  }
  final done = code == 'ok' || code == 'queued';
  attSnack(context, '${person.name}: ${StartFor.message(code) ?? StartFor.message('invalid')!}',
      ok: done || code == 'started', kind: code == 'queued' || code == 'started' ? AttToast.info : null);
  return (code: code, at: at);
}
