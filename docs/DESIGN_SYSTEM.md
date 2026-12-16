# سیستەمی دیزاینی ئەپ (lib/theme.dart)

هەموو شاشەکان تەنها ئەم بەهایانە بەکاردێنن. ژمارە یان ڕەنگی hex ڕاستەوخۆ مەنووسە.

## ڕەنگ: `AppColors`
| ناو | بەکارهێنان |
|---|---|
| `brand`، `deepText`، `mint` | ناسنامەی ئەپ (سەوز) |
| `surface`، `paper`، `wash`، `line`، `ink`، `muted` | ڕوو، پاشبنەما، هێڵ، نووسین |
| `present` / `absent` / `leave` | هاتوو / نەهاتوو / مۆڵەت |
| `warn` | ئاگادارکردنەوە و چاوەڕوانی (زەرد) |
| `danger` | هەڵە و مەترسی |
| `info` | زانیاری |
| `fuel` | گاز و سووتەمەنی (ڕەنگی پۆل) |
| `soft(c)` / `fg(c)` | ڕەنگی پاستێلی تایبەت ← ئامادە بۆ دۆخی تاریک |

هەموو ئەمانە لە دۆخی تاریکدا خۆیان دەگۆڕن.

## نووسین: `AppText`
`tiny 10` (تەنها نیشانەی سەر نەخشە) · `xs 11` · `sm 12.5` · `md 14` · `lg 16` · `xl 18` · `h2 22` · `h1 28`.
ژمارە گەورەکانی ناو کارتی سەرەکی (30+) دەتوانن ڕاستەوخۆ بنووسرێن.
`FontWeight.w900` تەنها بۆ سەردێڕ و ژمارە بێت. بۆ نووسینی `sm` و بچووکتر، `w800` بەسە.

## گۆشە: `AppRadius`
`sm 8` (چیپی بچووک) · `md 12` (دوگمە و خانە) · `lg 16` (کارت) · `xl 22` (کارتی گەورە و پەنجەرە).

## بۆشایی: `AppSpace`
`xxs 4` · `xs 6` · `sm 8` · `md 12` · `lg 16` · `xl 24`.

## پارچە هاوبەشەکان (`attendance_widgets.dart`)
- پەنجەرەی خوارەوە: `showAttSheet` + `AttSheetFrame` + `attSheetButton`
- هەڵە و بەتاڵ: `attErrorView`، `attEmptyView`، `AttSheetFrame.info`
- لیست و grid: `attCardGrid`، `attStickyList`
- خانەی نووسین: `inputDecorationTheme`ی گشتی (`storeInput` تەنها ناو و یەکە زیاد دەکات)

## PDF: `PdfPalette` (lib/services/pdf_palette.dart)
هەمان ڕەنگەکانی ئەپ، بۆ هەموو PDF ـەکان.
