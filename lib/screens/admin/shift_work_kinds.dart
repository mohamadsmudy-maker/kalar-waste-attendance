// lib/screens/admin/shift_work_kinds.dart
//
// ⚙️ جۆرەکانی کاری شەفت (گەڵابە، تەنکەر، کابیسە…): ناو، ناونیشان و نرخی مانگانەی شۆفێر و کرێکار.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/digits.dart';
import '../../services/shift_work.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'shift_work_entry_screen.dart' show parseMoney;
import 'shift_work_screen.dart' show shiftColor, shiftIcon, shiftLabel;
import '../../widgets/app_window.dart';

Future<void> showWorkKinds(BuildContext context, ShiftWorkService service) =>
    showAppPage<void>(context, (_) => _KindsSheet(service: service));

class _KindsSheet extends StatefulWidget {
  const _KindsSheet({required this.service});

  final ShiftWorkService service;

  @override
  State<_KindsSheet> createState() => _KindsSheetState();
}

class _KindsSheetState extends State<_KindsSheet> {
  List<WorkKind>? _kinds;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final k = await widget.service.kinds();
      if (mounted) {
        setState(() {
          _kinds = k;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  Future<void> _edit(WorkKind? k, String shift) async {
    final saved = await showAttSheet<bool>(context, (_) => _KindForm(service: widget.service, kind: k, shift: shift));
    if (saved == true && mounted) await _load();
  }

  String _sub(WorkKind k) {
    String side(String title, num? s) => '$title: ${s == null ? '—' : AttendanceService.money(s)}';
    return '${side(k.driverTitle, k.driverSalary)}\n${side(k.workerTitle, k.workerSalary)}${k.active ? '' : '\nناچالاک'}';
  }

  @override
  Widget build(BuildContext context) {
    final kinds = _kinds;
    return AttSheetFrame(
      title: 'جۆرەکانی کار',
      subtitle: 'نرخی مانگانەی هەر کارێک لە هەر شەفتێکدا',
      accent: attGreen,
      icon: Icons.tune_rounded,
      children: [
        if (_error != null)
          attErrorView(_error!, _load)
        else if (kinds == null)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else
          for (final s in const ['evening', 'morning']) ...[
            AttSheetFrame.label(shiftLabel(s),
                trailing: TextButton.icon(
                  key: ValueKey('add-kind-$s'),
                  onPressed: () => _edit(null, s),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('زیادکردن'),
                )),
            for (final k in kinds.where((k) => k.shift == s))
              attSheetRow(
                key: ValueKey('kind-row-${k.id}'),
                icon: shiftIcon(s),
                color: k.active ? shiftColor(s) : AppColors.muted,
                title: k.name,
                sub: _sub(k),
                onTap: () => _edit(k, s),
              ),
          ],
      ],
    );
  }
}

class _KindForm extends StatefulWidget {
  const _KindForm({required this.service, required this.kind, required this.shift});

  final ShiftWorkService service;
  final WorkKind? kind;
  final String shift;

  @override
  State<_KindForm> createState() => _KindFormState();
}

class _KindFormState extends State<_KindForm> {
  late final _name = TextEditingController(text: widget.kind?.name ?? '');
  late final _driverTitle = TextEditingController(text: widget.kind?.driverTitle ?? 'شۆفێر');
  late final _workerTitle = TextEditingController(text: widget.kind?.workerTitle ?? 'ژینگەپارێز');
  late final _driverSalary = TextEditingController(text: widget.kind?.driverSalary?.round().toString() ?? '');
  late final _workerSalary = TextEditingController(text: widget.kind?.workerSalary?.round().toString() ?? '');
  late bool _active = widget.kind?.active ?? true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _driverTitle, _workerTitle, _driverSalary, _workerSalary]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final bad = _name.text.trim().isEmpty ||
        _driverTitle.text.trim().isEmpty ||
        _workerTitle.text.trim().isEmpty ||
        [_driverSalary, _workerSalary].any((c) => c.text.trim().isNotEmpty && parseMoney(c.text) == null);
    if (bad) {
      attSnack(context, 'ناو و ناونیشانەکان بنووسە؛ نرخ ژمارەیەکی دروست بێت', ok: false);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await widget.service.saveKind(
        id: widget.kind?.id,
        shift: widget.shift,
        name: _name.text.trim(),
        driverTitle: _driverTitle.text.trim(),
        workerTitle: _workerTitle.text.trim(),
        driverSalary: parseMoney(_driverSalary.text),
        workerSalary: parseMoney(_workerSalary.text),
        active: _active,
      );
      if (!mounted) return;
      if (r == 'ok') {
        Navigator.pop(context, true);
        return;
      }
      attSnack(context, r == 'duplicate' ? 'ئەم ناوە لەم شەفتەدا هەیە' : 'پاشەکەوت نەکرا', ok: false);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _field(TextEditingController c, String label, {bool number = false, Key? key}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          key: key,
          controller: c,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          inputFormatters: number ? wholeInput : null,
          textDirection: number ? TextDirection.ltr : TextDirection.rtl,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) => AttSheetFrame(
        title: widget.kind == null ? 'جۆری نوێ' : widget.kind!.name,
        subtitle: 'شەفتی ${shiftLabel(widget.shift)}',
        accent: shiftColor(widget.shift),
        icon: shiftIcon(widget.shift),
        button: attSheetButton(
          key: const ValueKey('save-kind'),
          label: 'پاشەکەوتکردن',
          icon: Icons.check_rounded,
          color: AppColors.fill(attGreen),
          onPressed: _busy ? null : _save,
        ),
        children: [
          _field(_name, 'ناو (بۆ نموونە: گەڵابە)', key: const ValueKey('kind-name')),
          _field(_driverTitle, 'ناونیشانی شۆفێر'),
          _field(_driverSalary, 'مووچەی مانگانەی شۆفێر (ئارەزوومەندانە)', number: true),
          _field(_workerTitle, 'ناونیشانی کرێکار'),
          _field(_workerSalary, 'مووچەی مانگانەی کرێکار (ئارەزوومەندانە)', number: true),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            title: const Text('چالاک'),
            subtitle: const Text('ناچالاک لە لیستی هەڵبژاردن دیار نییە'),
          ),
        ],
      );
}
