// lib/services/file_export.dart
//
// 📤 ناردن/پاشەکەوتکردنی فایل (Excel):
//   مۆبایل: پەنجەرەی Share (WhatsApp، Telegram، ...)
//   کۆمپیوتەر (Windows/Mac/Linux): دەپرسێت لە کوێ پاشەکەوت بکرێت (دوایین فۆڵدەر، یەکەم جار Downloads)
//   و دوای پاشەکەوتکردن خۆکارانە دەکرێتەوە. «پاشگەزبوونەوە» هیچ پاشەکەوت ناکات.
import 'dart:io';

import 'package:file_selector/file_selector.dart' show XTypeGroup, getSaveLocation;
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

const _lastDirKey = 'export.last_dir';

/// تاقیکردنەوەکان پەنجەرەی پاشەکەوتکردن ناکەنەوە: ڕاستەوخۆ لە Downloads
bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// پەنجەرەی «لە کوێ پاشەکەوت بکرێت؟» → ڕێڕەوی تەواو، یان null ئەگەر پاشگەز بووەوە
Future<String?> _askSavePath(String name) async {
  final downloads = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  if (_inTest) return '${downloads.path}${Platform.pathSeparator}$name';
  final prefs = await SharedPreferences.getInstance();
  var start = prefs.getString(_lastDirKey);
  if (start == null || !Directory(start).existsSync()) start = downloads.path;
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1);
  final loc = await getSaveLocation(
    suggestedName: name,
    initialDirectory: start,
    confirmButtonText: 'پاشەکەوت',
    acceptedTypeGroups: [if (ext.isNotEmpty) XTypeGroup(label: ext.toUpperCase(), extensions: [ext])],
  );
  if (loc == null) return null;
  var path = loc.path;
  if (ext.isNotEmpty && !path.toLowerCase().endsWith('.${ext.toLowerCase()}')) path = '$path.$ext';
  await prefs.setString(_lastDirKey, File(path).parent.path);
  return path;
}

/// → ڕێڕەوی فایلەکە ئەگەر لە کۆمپیوتەر پاشەکەوت کرا؛ null ئەگەر Share کرا یان پاشگەز بووەوە
Future<String?> exportFile(Uint8List bytes, String name,
    {String mime = xlsxMime, String subject = '', bool open = true}) async {
  if (kIsWeb) {
    // وێب: وێبگەڕ فایلەکە دادەبەزێنێت (یان پەنجەرەی Share ی مۆبایل)
    await SharePlus.instance.share(
      ShareParams(files: [XFile.fromData(bytes, mimeType: mime, name: name)], fileNameOverrides: [name], subject: subject),
    );
    return null;
  }
  if (isDesktop) {
    final path = await _askSavePath(name);
    if (path == null) return null;
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    if (open) await launchUrl(Uri.file(file.path));
    return file.path;
  }
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: mime)], subject: subject));
  return null;
}
