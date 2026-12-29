// lib/services/outbox_reasons.dart
//
// 📤 کارێکی هەڵگیراو (بێ ئینتەرنێت) گەیشت بەڵام سێرڤەر ڕەتی کردەوە: هۆکارەکەی بە نووسین.
// هەمان کۆد لە بەشە جیاوازەکاندا واتای جیای هەیە («closed» لە مەخزەن و لە ئامادەبوون)، بۆیە بەپێی کارەکەیە.
import 'attendance_service.dart';
import 'receipt_service.dart';
import 'start_for.dart';
import 'store_service.dart' show StoreService;
import 'workshop_service.dart' show WorkshopService;

/// [job] = ناوی فەنکشنی سێرڤەر یان خشتەکە
String outboxReason(String code, String job) => switch (job) {
      'start_for' => StartFor.message(code) ?? AttendanceService.message(code),
      'store_receive' || 'store_issue' || 'store_lot_give' => StoreService.message(code),
      'workshop_save' => WorkshopService.message(code),
      'confirm_receipt' => ReceiptService.message(code),
      _ => AttendanceService.message(code),
    };
