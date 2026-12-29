import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_profile_screen.dart';
import 'package:kalar_waste_attendance/screens/store/store_issue_screen.dart';
import 'package:kalar_waste_attendance/services/pickup_service.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';

const _items = [StoreItem(id: 2, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 7, inQty: 10)];

void main() {
  test('the store accepts the "for another party" QR', () {
    expect(storeQrOk('KP:7'), isTrue);
    expect(storeQrOk('kp-00007'), isTrue);
    expect(pickupCode(7), 'KP:7');
    expect(pickupNumber(7), 'KP-00007');
  });

  test('the party goes in front of the note', () {
    const t = StoreTarget.worker(11, 'محمد', forParty: 'بەشی ژمێریاری');
    expect(t.noteFor(''), 'بۆ: بەشی ژمێریاری');
    expect(t.noteFor(' بۆ ژووری ٢ '), 'بۆ: بەشی ژمێریاری • بۆ ژووری ٢');
    expect(const StoreTarget.worker(11, 'محمد').noteFor('x'), 'x');
  });

  testWidgets('store: a KP QR shows the party and sends it in the note', (t) async {
    String? note;
    await t.pumpWidget(MaterialApp(
      home: StoreIssueScreen(
        items: _items,
        target: const StoreTarget.worker(11, 'محمد أحمد محمد', forParty: 'نوسینگەی سەرۆکی شارەوانی'),
        lastLoader: (i, to) async => const [],
        send: (i, q, to, n, rep, why) async {
          note = n;
          return const IssueResult('ok', onHand: 6);
        },
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('بۆ: نوسینگەی سەرۆکی شارەوانی'), findsOneWidget);
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect(note, 'بۆ: نوسینگەی سەرۆکی شارەوانی');
  });

  group('admin profile', () {
    tearDown(() {
      PickupService.staffLoader = () async => null;
    });

    testWidgets('two QR codes once the account is linked to a staff record', (t) async {
      await t.binding.setSurfaceSize(const Size(500, 2400));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final asked = <String>[];
      PickupService.staffLoader = () async => 11;
      PickupService.partiesLoader = () async => ['بەشی ژمێریاری'];
      PickupService.ticketMaker = (p) async {
        asked.add(p);
        return {'status': 'ok', 'id': 3, 'party': p};
      };
      await t.pumpWidget(const MaterialApp(home: AdminProfileScreen(name: 'محمد')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('profile-qr-self')), findsOneWidget);
      expect(find.text('KW-00011'), findsOneWidget);
      await t.tap(find.byKey(const Key('profile-qr-others')));
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(find.byKey(const Key('pickup-make'))).onPressed, isNull, reason: 'needs a name');
      await t.enterText(find.byKey(const Key('pickup-party')), 'نوسینگەی سەرۆکی شارەوانی');
      await t.pump();
      await t.tap(find.byKey(const Key('pickup-make')));
      await t.pumpAndSettle();
      expect(asked, ['نوسینگەی سەرۆکی شارەوانی']);
      expect(find.text('بۆ: نوسینگەی سەرۆکی شارەوانی'), findsOneWidget);
      expect(find.text('KP-00003'), findsOneWidget);
    });

    testWidgets('a recent party is one tap', (t) async {
      await t.binding.setSurfaceSize(const Size(500, 2400));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final asked = <String>[];
      PickupService.staffLoader = () async => 11;
      PickupService.partiesLoader = () async => ['بەشی ژمێریاری'];
      PickupService.ticketMaker = (p) async {
        asked.add(p);
        return {'status': 'ok', 'id': 4, 'party': p};
      };
      await t.pumpWidget(const MaterialApp(home: AdminProfileScreen(name: 'محمد')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('profile-qr-others')));
      await t.pumpAndSettle();
      await t.tap(find.text('بەشی ژمێریاری'));
      await t.pumpAndSettle();
      expect(asked, ['بەشی ژمێریاری']);
    });

    testWidgets('not linked: says so, no QR', (t) async {
      await t.binding.setSurfaceSize(const Size(500, 2400));
      addTearDown(() => t.binding.setSurfaceSize(null));
      PickupService.staffLoader = () async => null;
      await t.pumpWidget(const MaterialApp(home: AdminProfileScreen(name: 'محمد')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('profile-no-staff')), findsOneWidget);
      expect(find.byKey(const Key('profile-qr-self')), findsNothing);
    });
  });
}
