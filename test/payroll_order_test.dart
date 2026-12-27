// test/payroll_order_test.dart
//
// 🔢 لیستی مووچە بە ڕیزبەندی دوایین لیستی کۆمپانیا.
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart' show ClosedMonth;
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
import 'package:kalar_waste_attendance/services/payroll_order.dart';

const _street = 'ژینگەپارێز', _compactor = 'ژینگەپارێز سەر کابیسە', _market = 'ژینگەپارێز ناو بازاڕ', _tipper = 'ژینگە پارێز سەر گڵابە';

PayrollRow _row(int id, String title, {String? name, String shift = 'morning', String job = 'worker', num? salary}) => PayrollRow(
    workerId: id, name: name ?? 'کەسی $id', job: job, title: title, shift: shift,
    monthlySalary: salary ?? (title == _compactor ? 380000 : 330000), net: id * 1000);

List<int> _ids(List<PayrollRow> rows) => [for (final r in rows) r.workerId];

ClosedMonth _closed(int month, String by) => ClosedMonth(month: DateTime(2024, month), closedAt: null, closedBy: by);

void main() {
  tearDown(() {
    PayrollOrder.monthsLoader = () async => const [];
    PayrollOrder.rowsLoader = (_) async => const [];
  });

  test('same people come in the order of the company list, not by the alphabet', () {
    final company = [_row(9, _compactor), _row(2, _compactor), _row(7, _market), _row(5, _street), _row(1, _street)];
    final app = [_row(1, _street), _row(2, _compactor), _row(5, _street), _row(7, _market), _row(9, _compactor)];
    expect(_ids(PayrollOrder.like(app, company)), [9, 2, 7, 5, 1]);
  });

  test('new people go to the end of their own group; a lone row inside another group is not a group', () {
    final company = [
      for (var i = 1; i <= 8; i++) _row(i, _compactor),
      _row(11, _market),
      for (var i = 21; i <= 24; i++) _row(i, _street),
      _row(9, _compactor), // تەنها یەک کەس لەناو جادەدا
      for (var i = 25; i <= 26; i++) _row(i, _street),
    ];
    final app = [
      _row(31, _compactor), _row(32, _market), _row(33, _street), _row(34, 'پاسەوان'), //
      for (final r in company.reversed) r,
    ];
    expect(_ids(PayrollOrder.like(app, company)),
        [1, 2, 3, 4, 5, 6, 7, 8, 31, 11, 32, 21, 22, 23, 24, 9, 25, 26, 33, 34]);
  });

  test('a worker of the street and the compactor stays in both places', () {
    final company = [_row(1, _compactor), _row(5, _compactor), _row(3, _street), _row(5, _street), _row(4, _street)];
    final app = [_row(5, _street), _row(5, _compactor), _row(4, _street), _row(3, _street), _row(1, _compactor)];
    final r = PayrollOrder.like(app, company);
    expect([for (final x in r) (x.workerId, x.title)],
        [(1, _compactor), (5, _compactor), (3, _street), (5, _street), (4, _street)]);
  });

  test('a renewed record is found by its name', () {
    final company = [_row(60, _compactor, name: 'هێمن أحمد كريم'), _row(2, _compactor), _row(3, _street)];
    final app = [_row(2, _compactor), _row(3, _street), _row(113, _compactor, name: 'هێمن  احمد کریم')];
    expect(_ids(PayrollOrder.like(app, company)), [113, 2, 3]);
  });

  test('sheets stay apart, and one without a company sheet keeps its order', () {
    final company = [_row(2, 'شۆفێر', job: 'driver'), _row(1, 'شۆفێر', job: 'driver'), _row(3, _street)];
    final app = [_row(3, _street), _row(1, 'شۆفێر', job: 'driver'), _row(2, 'شۆفێر', job: 'driver'), _row(8, _street, shift: 'evening'), _row(6, _street, shift: 'evening')];
    final r = PayrollOrder.like(app, company);
    expect(_ids(r), [2, 1, 3, 8, 6]);
    expect(r.fold<num>(0, (a, x) => a + x.net), app.fold<num>(0, (a, x) => a + x.net), reason: 'nobody is lost or doubled');
  });

  group('evening work place', () {
    // ئەپەکە بۆ ئێواران ناونیشانی بەیانیان دەنووسێت
    final company = [_row(1, _compactor), _row(1, _tipper, shift: 'evening', salary: 210000)];
    String evening(List<PayrollRow> app) => PayrollOrder.like(app, company).firstWhere((r) => r.shift == 'evening').title;

    test('taken from the company list when the app only repeats the morning one', () {
      expect(evening([_row(1, _compactor), _row(1, _compactor, shift: 'evening', salary: 210000)]), _tipper);
    });

    test('kept when the worker has only the evening, or another salary, or the same place', () {
      expect(evening([_row(1, _compactor, shift: 'evening', salary: 210000)]), _compactor);
      expect(evening([_row(1, _compactor), _row(1, _compactor, shift: 'evening', salary: 350000)]), _compactor);
      const spelled = 'ژینگەپارێز سەر گڵابە';
      expect(evening([_row(1, spelled, salary: 210000), _row(1, spelled, shift: 'evening', salary: 210000)]), spelled);
    });

    test('everything else on the row stays the same', () {
      final a = _row(1, _compactor, shift: 'evening', salary: 210000);
      final b = PayrollOrder.like([_row(1, _compactor), a], company).last;
      expect((b.name, b.job, b.shift, b.monthlySalary, b.net, b.workDays), (a.name, a.job, a.shift, a.monthlySalary, a.net, a.workDays));
    });
  });

  group('which company list', () {
    final app = [_row(1, _street), _row(2, _street)];
    late List<int> asked;
    setUp(() {
      asked = [];
      PayrollOrder.rowsLoader = (m) async {
        asked.add(m.month);
        return [_row(2, _street), _row(1, _street)];
      };
    });

    test('the newest imported one before the month', () async {
      PayrollOrder.monthsLoader = () async => [
            _closed(11, 'هاوردەکردنی Excel — ئازاد'), _closed(10, 'ئازاد'), _closed(8, 'هاوردەکردنی Excel — ئازاد'), //
          ];
      expect(_ids(await PayrollOrder.apply(app, DateTime(2024, 12))), [2, 1]);
      expect(_ids(await PayrollOrder.apply(app, DateTime(2024, 10))), [2, 1]);
      expect(_ids(await PayrollOrder.apply(app, DateTime(2024, 5))), [2, 1], reason: 'nothing before it: the first one after');
      expect(asked, [11, 8, 8]);
    });

    test('an imported month already has the order of its own file', () async {
      PayrollOrder.monthsLoader = () async => [_closed(11, 'هاوردەکردنی Excel — ئازاد'), _closed(10, 'هاوردەکردنی Excel — ئازاد')];
      expect(_ids(await PayrollOrder.apply(app, DateTime(2024, 11))), [1, 2]);
      expect(asked, isEmpty);
    });

    test('no company list, or no connection: the list stays as it is', () async {
      PayrollOrder.monthsLoader = () async => [_closed(11, 'ئازاد')];
      expect(await PayrollOrder.apply(app, DateTime(2024, 12)), same(app));
      PayrollOrder.monthsLoader = () async => throw Exception('offline');
      expect(await PayrollOrder.apply(app, DateTime(2024, 12)), same(app));
    });
  });
}
