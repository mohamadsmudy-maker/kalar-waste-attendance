// lib/services/file_export.dart
//
// 📤 ناردن/پاشەکەوتکردنی فایل (Excel):
//   مۆبایل: پەنجەرەی Share (WhatsApp، Telegram، ...)
//   کۆمپیوتەر (Windows/Mac/Linux): لە فۆڵدەری Downloads پاشەکەوت دەکرێت و خۆکارانە دەکرێتەوە (Excel)
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// → ڕێڕەوی فایلەکە ئەگەر لە کۆمپیوتەر پاشەکەوت کرا، یان null ئەگەر Share کرا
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
    final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$name');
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
