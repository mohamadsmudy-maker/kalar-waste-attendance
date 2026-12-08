// lib/services/fine_doc_pdf.dart
//
// 📄 بەڵگەنامەی لێبڕین (بۆ چاپ و دانی بە کرێکار ئەگەر سکاڵای هەبوو):
//   لۆگۆ، ناو، تیم، بەروار، هۆکار، بڕ، تۆمارکەر، وێنەی شوێنەکە، شوێن (QR بۆ Google Maps) و واژۆ.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_tools.dart';
import 'attendance_service.dart';
import 'file_export.dart';

const _green = PdfColor.fromInt(0xFF14563C); // سەوزی لۆگۆکە
const _red = PdfColor.fromInt(0xFFC62828);
const _muted = PdfColor.fromInt(0xFF5E7368);
const _line = PdfColor.fromInt(0xFFDCE5DF);
const _mint = PdfColor.fromInt(0xFFF1F7F3);

class FineDocPdf {
  FineDocPdf._();

  /// وێنەی بەڵگە لە Storage (null ئەگەر نەبێت یان نەگەیشت)
  static Future<Uint8List?> photoBytes(String? path) async {
    if (path == null) return null;
    try {
      return await Supabase.instance.client.storage.from('complaints').download(path);
    } catch (_) {
      return null;
    }
  }

  static String mapsUrl(double lat, double lng) => 'https://maps.google.com/?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

  static Future<Uint8List> build(
    AttAdjustment a, {
    required String teamName,
    required String shiftName,
    Uint8List? photo,
  }) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo();
    final doc = pw.Document(theme: theme);
    final overtime = a.isOvertime;
    final color = overtime ? _green : _red;
    final title = overtime ? 'بەڵگەی ئیزافی کار' : 'بەڵگەی لێبڕین';

    pw.Widget row(String k, String v, {bool bold = false, PdfColor? c}) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line))),
          child: pw.Row(children: [
            pw.SizedBox(width: 110, child: pw.Text(k, style: const pw.TextStyle(color: _muted, fontSize: 11))),
            pw.Expanded(
              child: pw.Text(v.isEmpty ? '—' : v,
                  style: pw.TextStyle(fontSize: bold ? 13 : 11.5, fontWeight: bold ? pw.FontWeight.bold : null, color: c)),
            ),
          ]),
        );

    final hasLoc = a.lat != null && a.lng != null;
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(30),
        textDirection: pw.TextDirection.rtl,
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          // سەرپەڕە
          pw.Row(children: [
            if (logo != null) pw.Image(logo, width: 58, height: 58),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('ژینگەپارێزی کەلار', style: const pw.TextStyle(fontSize: 11, color: _muted)),
                pw.Text(title, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: color)),
              ]),
            ),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('ژمارە: ${a.id}', style: const pw.TextStyle(fontSize: 10, color: _muted)),
              pw.Text(AttendanceService.dmy(a.date), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            ]),
          ]),
          pw.Divider(color: color, thickness: 2),
          pw.SizedBox(height: 6),
          pw.Container(
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Column(children: [
              row('ناوی کرێکار', a.workerName, bold: true),
              row('تیم', teamName),
              row('بەروار', AttendanceService.dmy(a.date)),
              row('شەفت', shiftName),
              row('هۆکار', a.why),
              row(overtime ? 'بڕی ئیزافی' : 'بڕی لێبڕین', '${AttendanceService.money(a.amount)} دینار', bold: true, c: color),
              row('تۆمارکراوە لەلایەن', a.createdBy),
            ]),
          ),
          pw.SizedBox(height: 12),
          // وێنە و شوێن
          if (photo != null || hasLoc)
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              if (photo != null)
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text('وێنەی شوێنەکە', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                    pw.SizedBox(height: 4),
                    pw.ClipRRect(
                      horizontalRadius: 8,
                      verticalRadius: 8,
                      child: pw.Image(pw.MemoryImage(photo), height: 300, fit: pw.BoxFit.cover),
                    ),
                  ]),
                ),
              if (photo != null && hasLoc) pw.SizedBox(width: 14),
              if (hasLoc)
                pw.Container(
                  width: 150,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(color: _mint, borderRadius: pw.BorderRadius.circular(8)),
                  child: pw.Column(children: [
                    pw.Text('شوێن (GPS)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                    pw.SizedBox(height: 6),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: mapsUrl(a.lat!, a.lng!),
                      width: 120,
                      height: 120,
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text('${a.lat!.toStringAsFixed(5)}, ${a.lng!.toStringAsFixed(5)}',
                        textDirection: pw.TextDirection.ltr, style: const pw.TextStyle(fontSize: 9)),
                    pw.Text('بە مۆبایل سکانی بکە بۆ بینینی لەسەر نەخشە',
                        textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8, color: _muted)),
                  ]),
                ),
            ]),
          pw.Spacer(),
          // واژۆ
          pw.Row(children: [
            for (final s in ['واژۆی کرێکار', 'واژۆی چاودێر', 'واژۆی بەڕێوەبەر'])
              pw.Expanded(
                child: pw.Column(children: [
                  pw.SizedBox(height: 34),
                  pw.Container(height: 1, margin: const pw.EdgeInsets.symmetric(horizontal: 14), color: _muted),
                  pw.SizedBox(height: 4),
                  pw.Text(s, style: const pw.TextStyle(fontSize: 10, color: _muted)),
                ]),
              ),
          ]),
        ]),
      ),
    );
    return doc.save();
  }

  /// دروستکردن و ناردن/پاشەکەوتکردن
  static Future<String?> share(AttAdjustment a, {required String teamName, required String shiftName}) async {
    final photo = await photoBytes(a.photo);
    final bytes = await build(a, teamName: teamName, shiftName: shiftName, photo: photo);
    return exportFile(bytes, 'belge_${a.id}.pdf', mime: 'application/pdf', subject: 'بەڵگەی لێبڕین — ${a.workerName}');
  }
}
