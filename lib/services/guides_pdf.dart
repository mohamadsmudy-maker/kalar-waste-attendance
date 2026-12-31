// lib/services/guides_pdf.dart
//
// 📄 ڕێنمایی چاپکراو بە کوردی: کرێکار، ڕێکخستنی مۆبایل (پاتری)، چاودێر.
// کۆنترۆڵ - «ڕێنمایی چاپکراو (PDF)».
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'admin_tools.dart' show PdfLogo, pdfLogo;
import 'features.dart';
import 'file_export.dart';
import 'pdf_palette.dart';

const _green = PdfPalette.brand; // سەوزی لۆگۆکە
const _mint = PdfColor.fromInt(0xFFE3F3E9);
const _muted = PdfPalette.muted;
const _deepBg = PdfPalette.deep;
const _gold = PdfPalette.gold;
const _goldSoft = PdfPalette.goldSoft;
const _warn = PdfColor.fromInt(0xFFFFF4EC);
const _warnLine = PdfColor.fromInt(0xFFF26B1D);

class GuidesPdf {
  GuidesPdf._();

  static Future<Uint8List> build() async {
    // بەپێی سویچەکانی ئێستای «کۆنترۆڵ»
    final f = FeatureService.current.value;
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
    final logo = await pdfLogo(PdfLogo.onGreen);
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

    pw.Widget header(String title, String subtitle) => pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _deepBg,
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(color: _gold, width: 1.5),
      ),
      child: pw.Row(
        children: [
          if (logo != null) pw.Image(logo, width: 56, height: 56),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                ),
                pw.Text(subtitle, style: const pw.TextStyle(fontSize: 10.5, color: _goldSoft)),
              ],
            ),
          ),
        ],
      ),
    );

    pw.Widget step(int n, String title, String body) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 9),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 24,
            height: 24,
            alignment: pw.Alignment.center,
            decoration: const pw.BoxDecoration(color: _mint, shape: pw.BoxShape.circle),
            child: pw.Text(
              '$n',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _green, fontSize: 12),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(title, style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold)),
                pw.Text(body, style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2)),
              ],
            ),
          ),
        ],
      ),
    );

    pw.Widget box(String title, List<String> lines) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 14),
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _warn,
        border: pw.Border.all(color: _warnLine, width: 1),
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
          for (final l in lines) pw.Text('•  $l', style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2)),
        ],
      ),
    );

    /// ڕێڕەوی ڕێکخستن بە ئینگلیزی (چەپ بۆ ڕاست) لە دێڕێکی جیادا
    pw.Widget path(String p) {
      // هەر بەشێک بە ئاراستەی خۆی (کوردی ڕاست بۆ چەپ، ئینگلیزی چەپ بۆ ڕاست)، ڕیزەکە چەپ بۆ ڕاست
      final kurdish = RegExp(r'[\u0600-\u06FF]');
      final parts = p.split(' > ');
      return pw.Container(
        margin: const pw.EdgeInsets.only(top: 3),
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: pw.BoxDecoration(color: _mint, borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Directionality(
          textDirection: pw.TextDirection.ltr,
          child: pw.Wrap(
            crossAxisAlignment: pw.WrapCrossAlignment.center,
            children: [
              for (final (i, part) in parts.indexed) ...[
                if (i > 0) pw.Text('  >  ', style: const pw.TextStyle(fontSize: 10.5, color: _muted)),
                pw.Text(
                  part,
                  textDirection: kurdish.hasMatch(part) ? pw.TextDirection.rtl : pw.TextDirection.ltr,
                  style: pw.TextStyle(fontSize: 10.5, fontWeight: kurdish.hasMatch(part) ? pw.FontWeight.bold : null),
                ),
              ],
            ],
          ),
        ),
      );
    }

    pw.Widget pathStep(int n, String title, String body, List<String> paths) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 9),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 24,
            height: 24,
            alignment: pw.Alignment.center,
            decoration: const pw.BoxDecoration(color: _mint, shape: pw.BoxShape.circle),
            child: pw.Text(
              '$n',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _green, fontSize: 12),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(title, style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold)),
                if (body.isNotEmpty) pw.Text(body, style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2)),
                for (final x in paths) path(x),
              ],
            ),
          ),
        ],
      ),
    );

    pw.Widget brandPaths(String name, List<String> paths) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            name,
            textDirection: pw.TextDirection.ltr,
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: _green),
          ),
          for (final x in paths) path(x),
        ],
      ),
    );

    pw.Widget footer() => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 10),
      child: pw.Text(
        'ژینگەپارێزی کەلار — بۆ هەر پرسیارێک پەیوەندی بە چاودێرەکەت بکە',
        style: const pw.TextStyle(fontSize: 9, color: _muted),
      ),
    );

    pw.Page page(List<pw.Widget> children) => pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 22),
      textDirection: pw.TextDirection.rtl,
      build: (_) =>
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [...children, pw.Spacer(), footer()]),
    );

    // ── ١. کرێکار ─────────────────────────────────────────────────
    doc.addPage(
      page([
        header('ڕێنمایی کرێکار', 'ئەپی «ژینگەپارێزی کەلار» — چۆن بەکاری بهێنیت'),
        step(
          1,
          'دامەزراندن',
          'فایلی ئەپەکە (ghiyabat-karkaran.apk) بکەرەوە - «Install». ئەگەر پرسیاری کرد، «Allow from this source» هەڵبکە.',
        ),
        step(
          2,
          'چوونەژوورەوە',
          'ئاسانترین: «چوونەژوورەوە بە QR ی کارتەکەت» دابگرە و کامێرا بەرەو QR ی سەر کارتەکەت بگرە. '
              'یان ژمارەی مۆبایل و پاسۆردی سەر کارتەکە بنووسە - «چوونەژوورەوە». تەنها یەکجار پێویستە.',
        ),
        step(
          3,
          'وێنەی سەرەکی (تەنها یەکجار)',
          'لە ژوورێکی ڕووناکدا سەرت بخە ناوەڕاستی چێوەکە، چاوەکانت دابخە و بیانکەرەوە، پاشان 2 چرکە مەجووڵێ؛ وێنەکە خۆی دەگیرێت. '
              'پاشان چاوەڕێ بکە تا بەڕێوەبەر پەسەندی دەکات.',
        ),
        step(
          4,
          'هەموو ڕۆژێک لە شوێنی ئامادەبوون',
          'لۆکەیشن (GPS) هەڵبکە - دوگمەی گەورەی پرتەقاڵی «دەستپێکردنی کار» - سێلفییەک بگرە. '
              'ئەگەر ئەپەکە پرسی «ڕێگەدان»، «Allow» دابگرە.'
              '${f.lateIsAbsent ? ' لە کاتی خۆیدا دایبگرە: ${f.lateMinutes} خولەک دوای سەرەتای کار دوگمەکە دادەخرێت و بە ئامادەنەبوو دەژمێردرێیت.' : ''}',
        ),
        step(
          5,
          'لە کاتی کاردا',
          'ئەپەکە بە تەواوی دامەخە (Force stop مەکە)، لۆکەیشن مەکوژێنەوە، و مۆبایلەکە هەمیشە لەگەڵ خۆت بێت.'
              '${f.oneStart ? ' ئەپەکە مەسڕەوە: لە ڕۆژێکدا تەنها یەک جار دەست پێ دەکرێت، و ئەوەی لە کاتی کاردا بیسڕێتەوە بە ئامادەنەبوو دەژمێردرێت.' : ''}',
        ),
        step(
          6,
          'پشکنینی لەناکاو',
          'هەندێک جار مۆبایلەکەت دەنگ دەدات: «پشکنینی لەناکاو». لە ماوەی چەند خولەکدا ئەپەکە بکەرەوە و سێلفییەک بگرە. '
              'ئەگەر ماوەیەکی زۆر لە یەک شوێن وەستابیت، یان لەگەڵ کەسێکی تر بیت، ئەپەکە داوای سێلفیت لێ دەکات — ئاساییە.',
        ),
        step(
          7,
          'کۆتایی کار',
          'لە کۆتایی کاتی کاردا خۆکار کۆتایی دێت. ئەگەر پێویستە زووتر بڕۆیت، «کۆتایی کار» دابگرە و هۆکارەکە بنووسە.',
        ),
        step(
          8,
          '«مووچە و لێبڕینەکانم»',
          'لە مێنیوی سێ هێڵ (لای ڕاستی سەرەوە) دەیکەیتەوە: مووچە، ڕۆژانی ئامادەنەبوون، مۆڵەت و لێبڕینەکانت دەبینیت، و دەتوانیت داوای مۆڵەت بکەیت.',
        ),
        box('گرنگ', [
          'کارتەکەت بە کەس مەدە و وێنەی مەنێرە. ئەگەر ون بوو، یەکسەر بە چاودێرەکەت بڵێ تا کارتی نوێت بۆ دروست بکرێت.',
          'شوێن و سێلفی تەنها لە کاتی کاردا تۆمار دەکرێن، نەک لە دەرەوەی کار.',
          'ئەکاونتەکەت تەنها لەسەر مۆبایلی خۆت کار دەکات. هەڵگرتنی مۆبایلی هاوڕێ یان جێهێشتنی مۆبایل ئاشکرا دەبێت.',
          'بەرنامەی گۆڕینی شوێن (Fake GPS) ڕێگەی پێ نادرێت و بۆ بەڕێوەبەر دەردەکەوێت.',
          'ئەگەر ئینتەرنێت نەبوو کێشە نییە: ئەپەکە هەڵیدەگرێت و دواتر دەینێرێت.',
          if (f.startBySupervisor)
            'ئەگەر مۆبایلەکەت پاتریی نەماوە یان ئەپەکەت کار ناکات، لە کاتی خۆیدا بچۆ لای چاودێرەکەت: بە مۆبایلی خۆی دەستت بۆ پێ دەکات.',
        ]),
      ]),
    );

    // ── ٢. ڕێکخستنی مۆبایل ────────────────────────────────────────
    doc.addPage(
      page([
        header('ڕێکخستنی مۆبایل', 'بۆ ئەوەی مۆبایل لە کاتی کاردا ئەپەکە نەکوژێنێت (یەکجار بیکە)'),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10),
          child: pw.Text(
            'زۆربەی مۆبایلەکان بۆ پاراستنی پاتری ئەپەکان لە پشتەوە دەکوژێنن. ئەو کاتە شوێنەکەت نانێردرێت '
            'و وا دەردەکەوێت کە لە کار نەبوویت. ئەم ڕێکخستنانە یەکجار بکە:',
            style: const pw.TextStyle(fontSize: 11, lineSpacing: 2),
          ),
        ),
        pathStep(
          1,
          'هەموو مۆبایلێک',
          'پاتری ئەم ئەپە بکە بە «بێ سنوور». کاتێک ئەپەکە پرسیاری ڕێگەی کارکردن لە پشتەوەی کرد، «Allow» دابگرە.',
          ['Settings > Apps > ژینگەپارێزی کەلار > Battery > Unrestricted'],
        ),
        pathStep(2, 'لۆکەیشن', 'لۆکەیشن هەڵبکە بە وردی بەرز:', [
          'Settings > Location > On  +  Google Location Accuracy',
          'Settings > Apps > ژینگەپارێزی کەلار > Permissions > Location > Use precise location',
        ]),
        pathStep(3, 'کات', 'کاتی مۆبایل با خۆکار بێت:', ['Settings > Date & time > Set time automatically']),
        pw.SizedBox(height: 8),
        pw.Text('بەپێی جۆری مۆبایل:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12.5)),
        brandPaths('Xiaomi / Redmi / POCO', [
          'Settings > Apps > Manage apps > ژینگەپارێزی کەلار > Autostart: On',
          'Settings > Apps > Manage apps > ژینگەپارێزی کەلار > Battery saver > No restrictions',
        ]),
        brandPaths('Samsung', [
          'Settings > Battery > Background usage limits > Never sleeping apps > + ژینگەپارێزی کەلار',
        ]),
        brandPaths('Huawei / Honor', [
          'Settings > Battery > App launch > ژینگەپارێزی کەلار > Manage manually (3 × On)',
        ]),
        brandPaths('Oppo / Realme / Vivo', [
          'Settings > Battery > ژینگەپارێزی کەلار > Allow background activity  +  Allow auto launch',
        ]),
        box('ئەگەر هێشتا کێشە هەبوو', [
          'ئەپەکە لە لیستی ئەپە کراوەکان (Recent apps) دامەخە.',
          'دوای نوێکردنەوەی مۆبایل (Update) ئەم ڕێکخستنانە دووبارە بپشکنە.',
          'چاودێرەکەت یارمەتیت دەدات.',
        ]),
      ]),
    );

    // ── ٣. چاودێر ─────────────────────────────────────────────────
    var n = 0;
    doc.addPage(
      page([
        header('ڕێنمایی چاودێر', 'ناردنی ئامادەنەبوون، جێگرەوە و داواکاری'),
        step(
          ++n,
          'چوونەژوورەوە',
          'لە ئەپەکە ئەکاونت دروست بکە (ناو، ژمارەی مۆبایل، پاسۆرد). بەڕێوەبەر ڕۆڵی «چاودێر» و تیمەکەت پێ دەدات.',
        ),
        step(
          ++n,
          'ناردنی ئامادەنەبوون هەموو ڕۆژێک',
          'شەفتەکە هەڵبژێرە. ڕەنگەکان: سەوز = دوگمەی کاری داگرتووە، سوور = نەهاتووە، شین = مۆڵەت. '
              'لەسەر ناوی ئەوانەی ئامادەنەبوون دابگرە - «ناردن». پێش کۆتا کات بینێرە (15 خولەک پێش ئاگادارت دەکاتەوە). '
              'تەنها یەک جار دەنێردرێت و پاشان قوفڵ دەبێت.',
        ),
        step(
          ++n,
          'گەڕان و فلتەر',
          'خانەی گەڕان هەمیشە لە سەرەوەیە و ناو بە پیتی کوردی یان عەرەبی دەدۆزێتەوە. فلتەرەکان (هەمووان، هاتوون، نەهاتوون، جێگرەوە، مۆڵەت، بێ ئەپ) لە ژێریدان. '
              'دوگمەی «سوورەکە وەک ئامادەنەبوون نیشانە بکە» هەموو ئەوانەی دەستیان پێنەکردووە بە یەکجار نیشانە دەکات؛ پێش ناردن بیپشکنە.',
        ),
        step(
          ++n,
          'کرێکاری بێ مۆبایل',
          'وێنەی ناگیرێت: ئەگەر نەهات لە لیستەکەدا وەک ئامادەنەبوو نیشانەی بکە، و لیستەکە بنێرە.'
              '${f.startBySupervisor ? ' ئەگەر مۆبایلی هەیە بەڵام ئەپەکەی کار ناکات: دەست لە ناوەکەی بدە - «هاتووە: بە مۆبایلی من دەستی پێ بکە» - وێنەی بگرە.' : ''}',
        ),
        step(
          ++n,
          'بێ ئینتەرنێت',
          'ئەگەر ئینتەرنێت نەبوو، ئامادەنەبوونەکە هەڵدەگیرێت و کاتێک ئینتەرنێت گەڕایەوە خۆکار دەنێردرێت.',
        ),
        step(
          ++n,
          'جێگرەوە',
          'پێش ناردن: لە سێ خاڵی تەنیشت ناوی نەهاتووەکە «جێگرەوە دابنێ» دابگرە و کرێکارەکەی تیمی تر هەڵبژێرە. نەهاتووەکە خۆکار نیشانە دەکرێت. '
              'ئەگەر لە شوێنی کەس نییە: «زیادکردنی جێگرەوە لە تیمێکی تر» - «کەس نییە، زیادەیە». '
              'با چاودێری سەر جادە لیستی خۆی ناردبێتیش، دەتوانیت کرێکارێکی ئەو بهێنیت: ئەو ڕۆژە لە لیستی تۆدا هەژمار دەکرێت و چاودێرەکەی خۆکار ئاگادار دەکرێتەوە.',
        ),
        step(++n, 'داواکاری', 'بۆ زیادکردن یان لابردنی کرێکار، و ئیزافی، داواکاری بنێرە؛ بەڕێوەبەر پەسەندی دەکات.'),
        step(++n, 'لێبڕین', 'بۆ کاری خراپ لێبڕین تۆمار بکە و هۆکارەکەی بنووسە.'),
        step(
          ++n,
          'لیستی مانگ بۆ چاپ',
          'لە مێنیوی سێ هێڵ (لای ڕاستی سەرەوە)، «لیستی ئەم مانگە» یان «لیستی مانگی پێشوو» لیستی ئامادەبوونی تیمەکەت بۆ چاپ و ئیمزا دەردەهێنێت.',
        ),
        step(++n, 'دەوامی خۆت', 'چاودێریش وەک کرێکار دوگمەی «دەستپێکردنی کار»ی هەیە و شوێنی تۆمار دەکرێت.'),
        box('گرنگ', [
          'ئامادەنەبوون ڕاستگۆیانە بنێرە: ئەپەکە دوگمەی کاری کرێکارەکان دەبینێت و ناکۆکییەکان بۆ بەڕێوەبەر دەردەکەون.',
          'ئەگەر کرێکارێک کارتەکەی ون کرد، یەکسەر بە بەڕێوەبەر بڵێ تا QR ـە کۆنەکە هەڵبوەشێنێتەوە.',
          'ئەپی خۆت بە پێی پەڕەی «ڕێکخستنی مۆبایل» ڕێک بخە.',
        ]),
      ]),
    );

    // ── ٤. سەرپەرشتیار ─────────────────────────────────────────────────
    doc.addPage(
      page([
        header('ڕێنمایی سەرپەرشتیار', 'کارت، باج، بەڵگەنامە و ڕاپۆرتەکان'),
        step(
          1,
          'کارتی چوونەژوورەوە (QR)',
          'بۆ تیمێک: ئەکاونتەکان - «کارتی QR ـی نوێ». بۆ یەک کەس: پرۆفایلی کرێکار - ئەکاونت - «کارتی QR ـی نوێ». '
              'QR تەنها لەو PDF ـەدا دەردەکەوێت؛ یەکسەر چاپی بکە. پاسۆرد ناگۆڕێت؛ ئەگەر لەبیری چووبێت «پاسۆردی نوێ» دابگرە.',
        ),
        step(
          2,
          'کارتی ون بوو',
          'پرۆفایلی کرێکار - ئەکاونت - «هەڵوەشاندنەوەی QR». QR ـە کۆنەکە یەکسەر کار ناکات، پاسۆرد دەمێنێت.',
        ),
        step(
          3,
          'باجی کرێکار',
          'بۆ یەک کەس: پرۆفایل - بەڵگەنامە - «باجی کرێکار (PDF)». بۆ تیمێک: بەکارهێنەران - «باجی کرێکارانی تیمێک (PDF)». '
              '9 باج لە هەر پەڕەیەکدا، پشتەوەکان لە پەڕەی دواتر بۆ چاپی دوو ڕوو.',
        ),
        step(
          4,
          'بەڵگەنامە',
          'پرۆفایل - بەڵگەنامە - «بەڵگەنامەی نوێ»: هی خۆی یان ئەندامی خێزان. «PDF بۆ چاپ (A4)» هەمووی ڕیز دەکات. '
              'بە «کاتی بەسەرچوون دابنێ»، 30 ڕۆژ پێش بەسەرچوون ئاگادار دەکرێیتەوە.',
        ),
        step(5, 'جل و ئامێر', 'پرۆفایل - زانیاری - «جل و ئامێر»: چی دراوە بە کرێکار و چی گەڕاوەتەوە.'),
        step(
          6,
          'ناوچەی کاری تیمەکان',
          'نەخشەی کرێکاران - دوگمەی پێنجگۆشە (ناوچەی کاری تیمەکان) - تیمەکە هەڵبژێرە و بە دەوری ناوچەکەدا کلیک بکە - «پاشەکەوتکردن». '
              'ئەگەر کرێکار لە کاتی کاردا لە دەرەوە بوو، ئاگادار دەکرێیتەوە.',
        ),
        step(
          7,
          'ڕاپۆرتەکان',
          'ڕاپۆرتی مانگ - «ڕاپۆرتی چاودێران» (کێ لیستەکەی لە کاتی خۆیدا ناردووە) و «بەسەرچوونی بەڵگەنامە». '
              'هەموو هەینییەک کورتەی هەفتە وەک ئاگادارکردنەوە دێت.',
        ),
        step(
          8,
          'کۆتایی مانگ',
          'لیستی مووچە دەربهێنە و بە «بەراوردی مووچە» لەگەڵ لیستی Excel ـی خۆتان بەراوردی بکە، پاشان مانگەکە دابخە.',
        ),
        box('گرنگ', [
          'زانیاری کەسی و وێنەی بەڵگەنامەکان تەنها سەرپەرشتیار دەیبینێت؛ PDF ـەکانیان بە ئاگاییەوە بڵاو بکەرەوە.',
          'دوای هەر وەشانێکی نوێ، APK ـەکە لە «کۆنترۆڵ - وەشانی نوێی ئەپ» بڵاو بکەرەوە.',
        ]),
      ]),
    );
    return doc.save();
  }

  static Future<String?> share() async =>
      exportFile(await build(), 'ڕێنمایی_ئەپی_ئامادەنەبوون.pdf', mime: 'application/pdf', subject: 'ڕێنمایی ئەپ');
}
