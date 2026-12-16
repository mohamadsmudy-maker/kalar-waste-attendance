# Handoff Spec: مەخزەن — هاتن بە وەسڵ، گەڕاندنەوە لە چاودێرەوە، ڕاپۆرتی هاتن

> Stack: Flutter (Material 3, RTL) + Supabase. Tokens: `lib/theme.dart` (`AppColors`, `AppText`, `AppRadius`, `AppSpace`) — بڕوانە `docs/DESIGN_SYSTEM.md`.

## Overview
سێ ڕووکار بۆ مەخزەندار (keeper) و ئەدمین:

1. **هاتنی کەرەستە** (`_ReceiveSheet`، `lib/screens/store/store_screen.dart`): تۆمارکردنی یەک یان چەند کەرەستە لەسەر یەک وەسڵ، لەگەڵ ژمارەی وەسڵ، دابینکەر و وێنەی وەسڵ.
2. **گەڕاندنەوەی بەشێک** (`LotDetailSheet`، `store_lots_screen.dart`): بۆ نموونە ٤٠ یەلەک درا بە چاودێر و ٢٠ی هێنایەوە. ئەو ٢٠ دانەیە لەسەر چاودێر لادەچێت و دەچێتەوە سەر مەخزەن.
3. **کارتی «هاتن و وەسڵەکان»** (`ReceiptsCard`، `store_report_screen.dart`): هەموو هاتنەکانی ناو ماوەی ڕاپۆرتەکە، بە پێی وەسڵ کۆکراونەتەوە.

بەکارهێنەر لە مەخزەندایە و زۆربەی کات مۆبایلێکی بە یەک دەست گرتووە، و ئینتەرنێتەکەی جاری وا هەیە دەپچڕێت. بۆیە هەموو کردارێک دەبێت بێ ئینتەرنێتیش کار بکات (Outbox).

## Layout
- **پەنجەرەکان** (Bottom sheet):
  - `StoreSheet`: `maxWidth 560`، لە ناوەڕاستی خوارەوە، گۆشەی سەرەوە 26.
  - ناوەڕۆکی پەنجەرەکە: `padding 20/10/20/20`، و بە کیبۆرد بەرز دەبێتەوە (`viewInsets.bottom`).
- **gridی کەرەستەکان**: ژمارەی ستوونەکان بە پێی پانی دەگۆڕێت. `≥600` = ٤، `≥380` = ٣، کەمتر = ٢. بۆشایی نێوانیان `AppSpace.sm`.
- **ڕاپۆرت**:
  - پانی `wide`: دوو ستوون. کارتەکان (لەوانە `ReceiptsCard`) لە ستوونی چەپن (flex 5)، و لیستەکان لە ستوونی ڕاست.
  - مۆبایل: هەموو کارتەکان لە یەک ستووندان.

## Design Tokens Used
| Token | Value | Usage |
|---|---|---|
| `AppColors.brand` | #14563C / تاریک #2F8F63 | ئایکۆنی وەسڵ، کەرەستەی هەڵبژێردراو |
| `AppColors.mint` | #E3F3E9 / #1E3A2C | پێشبینیی «ئێستا ← دوای هاتن»، لیستی هێڵەکان، pill |
| `AppColors.surface` | #FFF / #18241F | پاشبنەمای پەنجەرە و کارت |
| `AppColors.paper` | #F2F7F4 / #0E1613 | ڕیزی هەر وەسڵێک لە ڕاپۆرت |
| `AppColors.warn` | #B26A00 / #F0B458 | «ماوە لای» چاودێر |
| `AppColors.present` | #149046 | «دابەشکراو» |
| `AppColors.danger` | #C23B30 | `storeError` |
| `AppText.xl` (18 / w900) | | سەردێڕی پەنجەرە |
| `AppText.sm` (12.5) | | نووسینی لاوەکی و pill |
| `AppText.xs` (11) | | کات، کێ، تێبینی |
| `AppRadius.lg` (16) | | کارتی وەسڵ، خانەکان |
| `AppRadius.xl` (22) | | کارتی ڕاپۆرت |
| `AppSpace.sm/md` (8/12) | | بۆشایی نێوان بەشەکان |

## Components
| Component | Variant | Props | Notes |
|---|---|---|---|
| `_receiptBox()` | — | `_receipt`، `_supplier`، `_photo` | خانەکانی وەسڵ ئارەزوومەندانەن. ژمارەی وەسڵ `maxLength 60`، دابینکەر `120` |
| دوگمەی وێنە (`receive-photo`) | Outlined، بەرزی 46 | — | پەنجەرەیەک دەکاتەوە بۆ هەڵبژاردنی کامێرا یان گەلەری. وێنەکە دەکرێتە `maxWidth 1600` و `quality 72`، بە JPEG |
| بچووکەی وێنە | 56×56، گۆشە 10 | — | دوگمەی × (`receive-photo-remove`) وێنەکە لادەبات |
| `_linesBox()` (`receive-lines`) | — | `List<(item, qty, cost)>` | هەر هێڵێک: ئایکۆن + «بڕ یەکە ناو • نرخ د» + دوگمەی × |
| `receive-add-line` | Outlined | چالاکە کاتێک بڕێکی دروست نووسراوە | هێڵی ئێستا دەخاتە لیستەکەوە و خانەکانی بڕ و نرخ پاک دەکاتەوە. کەرەستەی هەڵبژێردراو وەک خۆی دەمێنێت |
| دوگمەی تۆمارکردن | Filled `_deep`، بەرزی 52 | — | نووسینەکەی: «تۆمارکردن»، یان «تۆمارکردنی N کەرەستە» کاتێک N > 1 |
| `lot-return` | Outlined، پانی تەواو، بەرزی 46 | — | تەنها بۆ keeper و بەشی کراوە و `_left > 0` دەردەکەوێت |
| دیالۆگی گەڕاندنەوە | AlertDialog | `lot-ret-qty`، `lot-ret-note`، `lot-ret-go` | لە سەرەتادا ژمارەکە = هەموو ئەوەی ماوە |
| `ReceiptsCard` | — | `from`، `to`، `loader` (بۆ تاقیکردنەوە) | داتاکەی خۆی جیا بار دەکات و `key`ـەکەی بە ماوەکە دەگۆڕێت |

## States and Interactions
| Element | State | Behavior |
|---|---|---|
| خانەی بڕ | بەتاڵ / ٠ | «+ کەرەستەیەکی تر» ناچالاکە. تۆمارکردن هەڵەی «بڕەکە بنووسە» دەدات (تەنها ئەگەر لیستەکەش بەتاڵ بێت) |
| تۆمارکردن | Loading | spinner 22px، و هەموو خانەکان `enabled:false` |
| تۆمارکردن | Partial fail | هێڵەکان یەک لە دوای یەک دەنێردرێن. ئەوانەی نێردران لادەبرێن، ئەوەی شکستی هێنا و دوای ئەویش لە لیستەکەدا دەمێننەوە، و هەڵەکە وەک «ناوی کەرەستە: هۆکار» دەردەکەوێت |
| تۆمارکردن | Offline | هەر هێڵێک دەچێتە Outbox. وێنەکە تەنها لەگەڵ یەکەم هێڵ دەنێردرێت (`photoPath`ـی هاوبەش). snack: «لە کاتی ئینتەرنێتدا دەنێردرێت» |
| تۆمارکردن | Success | پەنجەرەکە دادەخرێت. ئەگەر N > 1 بێت، snack: «N کەرەستە تۆمار کرا لەسەر یەک وەسڵ» |
| `lot-ret-go` | qty > ماوە یان < 1 | ناچالاکە و `errorText` «لە ١ تا N» دەردەکەوێت |
| گەڕاندنەوە | Success، بەشێک | `_qty -= n` و `_back += n`. خانەکان نوێ دەبنەوە، و لیستی گەڕانەوەکان دووبارە بار دەکرێت |
| گەڕاندنەوە | Success، هەمووی | سێرڤەر بەشەکە دادەخات و پەنجەرەکە بە `true` دادەخرێت |
| گەڕاندنەوە | Error | snack بە `lotMessage(status)`، وەک `too_many` یان `closed` |
| `receipt-photo-<id>` | Tap | signed URL (١ کاتژمێر) ← Dialog + `InteractiveViewer`، کە زووم بە دوو پەنجە ڕێگەپێدراوە |
| `receipts-more` | Tap | لە ٦ وەسڵەوە دەبێت بە هەمووی |

## Responsive Behavior
| Breakpoint | Changes |
|---|---|
| ≥ 900 (ڕاپۆرت wide) | دوو ستوون. کارتی وەسڵەکان لە ستوونی چەپە |
| 600–900 | gridی کەرەستەکان ٤ ستوونە. پەنجەرەکە `maxWidth 560`ـی هەیە و لە ناوەڕاستە |
| 380–600 | grid ٣ ستوونە. خانەکانی ژمارەی وەسڵ و دابینکەر لە یەک ڕیزدان (هەریەک `Expanded`) |
| < 380 | grid ٢ ستوونە. ناوی کەرەستەکان `ellipsis` دەبن |

## Edge Cases
- **Empty**:
  - ڕاپۆرت: «لەم ماوەیەدا هیچ شتێک نەهاتووەتە مەخزەن.»
  - گەڕانەوەکان: بەشەکە پیشان نادرێت.
- **وەسڵ بێ ژمارە**:
  - کۆکردنەوەی هێڵەکان یەکەم جار بە `receiptNo + supplier` دەکرێت.
  - ئەگەر ژمارە نەبوو، بە `photo` دەکرێت.
  - ئەگەر وێنەش نەبوو، هەر هێڵێک بە تەنها دەمێنێت (`StoreReceipt.group`).
  - نووسینەکەی «بێ ژمارەی وەسڵ» دەبێت.
- **ناوی درێژ**: ناوی کەرەستە لە grid `maxLines 1` و ellipsis ـە. لە ڕاپۆرت هێڵەکان بە «، » بەیەکەوە دەلکێنرێن و wrap دەکەن.
- **نرخ**: `0` وەک `null` هەڵدەگیرێت (`nullif`)، و لە کۆی گشتی ڕیز ناکرێت.
- **ڕێڕەوی وێنە**: سێرڤەر تەنها `^receipts/[A-Za-z0-9_\-/.]{1,180}$` وەردەگرێت. هەر شتێکی تر `invalid` دەبێت.
- **مافی دەستگەیشتن**: bucketی `store` تایبەتە. تەنها `is_store_keeper()` دەتوانێت بخوێنێتەوە یان بار بکات.
- **ناردنی دووبارە**: ئەگەر وێنەکە لە Outbox دووبارە نێردرا، `upsert: true` ڕێگری لە هەڵە دەکات.
- **Loading**: کارتی ڕاپۆرت spinnerی ناوەڕاستی هەیە، و ڕاپۆرتی سەرەکی چاوەڕێی ئەو ناکات.

## Animation / Motion
| Element | Trigger | Animation | Duration | Easing |
|---|---|---|---|---|
| پەنجەرەکان | open / close | Material bottom sheet | ڕێکخستنی بنەڕەتی Material | standard |
| دیالۆگی گەڕاندنەوە | close | fade (Material) | ~150ms | controllers دوای 600ms لادەبرێن |
| snack | پاش کردار | slide-in | ڕێکخستنی بنەڕەتی Material | — |

هیچ ئەنیمەیشنێکی زیادەی تر نییە. ئەمە بە ئەنقەستە، چونکە کردارەکان زۆر دووبارە دەبنەوە.

## Accessibility Notes
- **ڕیزبەندیی فۆکەس لە پەنجەرەی هاتن**: ژمارەی وەسڵ ← دابینکەر ← وێنە ← کەرەستە ← بڕ (autofocus) ← نرخ ← تێبینی ← «+ کەرەستەیەکی تر» ← تۆمارکردن.
- هەموو دوگمە ئایکۆنییەکان `tooltip`ـیان هەیە، کە وەک label بۆ screen reader دەخوێنرێتەوە: «لابردنی وێنە»، «لابردن»، «وێنەی وەسڵ».
- بەرزی هەموو دوگمەکان ≥ 46، بۆیە لە کەمترین ئەندازەی 44ی WCAG زیاترە.
- ڕەنگی `warn` و `danger` ڕێژەی جیاوازیی ≥ 4.5 یان هەیە لەسەر `surface`، و تاقیکردنەوەی `accessibility_test.dart` ئەمە دەپشکنێت.
- `errorText`ی دیالۆگەکە دەقە، نەک تەنها ڕەنگ.
- ڕاستەوچەپ (RTL) بە `Directionality` لە هەموو پەنجەرەکاندا دانراوە.

## Test keys
`receive-no`, `receive-supplier`, `receive-photo`, `receive-photo-remove`, `receive-lines`, `receive-add-line`, `receive-line-remove-<i>`, `receive-item-<id>`, `receive-preview`, `lot-return`, `lot-ret-qty`, `lot-ret-note`, `lot-ret-go`, `lot-ret-<id>`, `receipts-card`, `receipt-<id>`, `receipt-photo-<id>`, `receipts-more`.

## Backend (Supabase)
| RPC | Params | Returns |
|---|---|---|
| `store_receive` | `p_item, p_qty, p_cost, p_note, p_receipt, p_supplier, p_photo` | `ok` · `forbidden` · `invalid` · `not_found` |
| `store_lot_return` | `p_lot, p_qty, p_note` | `{status, returned, remaining, closed}` + push بۆ چاودێر (`lot-ret-<id>`) |
| `store_lot_returns_list` | `p_lot` | `id, qty, note, by_name, at` |
| `store_receipts` | `p_from, p_to` | هاتنەکان (`kind='in'`) بە وەسڵ، دابینکەر و وێنەوە، کە زۆرترینیان 1000 ـە |
| `store_lots_list` | `p_days` | + `taken` (qty + back) و `back` |
