// test/pro_frame_test.dart
//
// 🖼 چوارچێوەی هاوبەشی پەڕەکان: ڕوونیی نووسین لە ڕووناک و تاریک، ڕیزی فلتەر و گەڕان، و سەرپەڕەی کۆمپیوتەر.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/pro_frame.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

Future<void> _pump(WidgetTester t, Widget home, {double width = 1284, ThemeData? theme}) async {
  t.view.physicalSize = Size(width, 793);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: theme ?? AppTheme.light(),
    home: Directionality(textDirection: TextDirection.rtl, child: home),
  ));
  await t.pumpAndSettle();
}

void main() {
  tearDown(() => AppColors.dark = false);

  test('text colours are readable on every page background, light and dark', () {
    for (final dark in [false, true]) {
      AppColors.dark = dark;
      final backgrounds = {'surface': AppColors.surface, 'paper': AppColors.paper, 'wash': AppColors.wash};
      final texts = {
        'ink': AppColors.ink,
        'muted': AppColors.muted,
        'present': AppColors.present,
        'absent': AppColors.absent,
        'warn': AppColors.warn,
        'hiVisText': AppColors.hiVisText,
        'deepText': AppColors.deepText,
      };
      for (final b in backgrounds.entries) {
        for (final c in texts.entries) {
          expect(_contrast(c.value, b.value), greaterThanOrEqualTo(4.5), reason: '${c.key} on ${b.key}, dark: $dark');
        }
      }
    }
  });

  test('a coloured tag and a white label on a filled button are readable in both modes', () {
    const purple = Color(0xFF6D4C9F), mustard = Color(0xFFC9962B), blue = Color(0xFF5B8FEE);
    for (final dark in [false, true]) {
      AppColors.dark = dark;
      final colors = [
        AppColors.present, AppColors.absent, AppColors.leave, AppColors.warn, AppColors.fuel, //
        AppColors.brand, AppColors.hiVis, AppColors.hiVisText, purple, mustard, blue,
      ];
      for (final c in colors) {
        final tint = Color.alphaBlend(c.withValues(alpha: .12), AppColors.surface);
        expect(_contrast(AppColors.onTint(c), tint), greaterThanOrEqualTo(4.5), reason: '$c, dark: $dark');
        expect(_contrast(AppColors.onTint(c, min: 3), tint), greaterThanOrEqualTo(3), reason: 'icon $c, dark: $dark');
        expect(_contrast(Colors.white, AppColors.fill(c)), greaterThanOrEqualTo(4.5), reason: 'fill $c, dark: $dark');
      }
      expect(_contrast(AppColors.goldOnBrand, AppColors.fill(AppColors.brand)), greaterThanOrEqualTo(3));
    }
  });

  Widget filters() => Scaffold(
        body: ProFilterRow(
          filters: [
            for (var i = 0; i < 6; i++) ProPill(key: ValueKey('pill-$i'), label: 'فلتەر $i', count: i, selected: i == 0, onTap: () {}),
          ],
          search: ProSearch(fieldKey: const Key('search'), hint: 'گەڕان', onChanged: (_) {}),
        ),
      );

  testWidgets('computer: the search sits beside the filters; phone: filters are one line that scrolls', (t) async {
    await _pump(t, filters());
    final search = t.getRect(find.byKey(const Key('search')));
    final first = t.getRect(find.byKey(const ValueKey('pill-0')));
    expect(first.top, lessThan(search.bottom));
    expect(search.top, lessThan(first.bottom), reason: 'the same row');
    expect(search.right, lessThan(first.left), reason: 'right to left: filters first');

    await _pump(t, filters(), width: 390);
    final tops = {for (var i = 0; i < 6; i++) t.getRect(find.byKey(ValueKey('pill-$i'))).top};
    expect(tops, hasLength(1), reason: 'one line');
    expect(t.getRect(find.byKey(const Key('search'))).width, greaterThan(340), reason: 'as wide as the page');
    expect(t.takeException(), isNull);
  });

  testWidgets('a filter pill says whether it is selected and can be tapped', (t) async {
    final handle = t.ensureSemantics();
    var taps = 0;
    await _pump(t, Scaffold(body: Center(child: ProPill(label: 'هەموو', selected: true, count: 4, onTap: () => taps++))), width: 390);
    expect(t.getSize(find.byType(ProPill)).height, greaterThanOrEqualTo(44), reason: 'large enough for a finger');
    expect(t.getSemantics(find.byType(ProPill)), isSemantics(isSelected: true, isButton: true));
    await t.tap(find.text('هەموو'));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('page header: tall and light beside the side list, the usual green bar elsewhere', (t) async {
    Widget page() => Scaffold(appBar: ProBar(title: const ProBarTitle('وەرشە', subtitle: 'چاککردنەوە')), body: const SizedBox());
    await _pump(t, page(), width: 390);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('چاککردنەوە'), findsOneWidget);

    await t.pumpWidget(const SizedBox()); // Theme نوێ، بێ گۆڕانی هێواش
    await _pump(t, page(), theme: ProDesk.theme(AppTheme.light()));
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('چاککردنەوە'), findsOneWidget);
    expect(t.getSize(find.byType(ProBar)).height, ProDesk.bar, reason: 'as tall as the top of the side list');
    expect(t.widget<Material>(find.descendant(of: find.byType(ProBar), matching: find.byType(Material)).first).color, AppColors.surface);
    expect(t.takeException(), isNull);
  });
}
