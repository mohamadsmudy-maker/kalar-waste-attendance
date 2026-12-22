// lib/screens/admin/admin_settings_tab.dart
//
// تابی «ڕێکخستن» ـی پانێڵی ئەدمین (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// ڕێکخستن: ناوی تیمەکان و کاتی ناردن
// ═══════════════════════════════════════════════════════════════════
class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.teams, required this.shifts, required this.onChanged});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback onChanged;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late final Map<String, TextEditingController> _teamName = {
    for (final t in widget.teams) t.key: TextEditingController(text: t.name),
  };
  late final Map<String, TextEditingController> _shiftName = {
    for (final s in widget.shifts) s.key: TextEditingController(text: s.name),
  };
  /// "team/shift" ← کاتەکان
  Map<String, TeamHours>? _hours;

  /// تیمەکانی کە کرێکارەکانی بەیەکەوە کار دەکەن
  late final Map<String, bool> _worksTogether = {for (final t in widget.teams) t.key: t.worksTogether};
  late final Map<String, bool> _detailed = {for (final t in widget.teams) t.key: t.detailedTracking};
  bool _saving = false;
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void initState() {
    super.initState();
    AttendanceService.teamHours().then((h) {
      if (mounted) setState(() => _hours = h);
    }).catchError((Object e) {
      debugPrint('⚠️ team hours: $e');
      if (mounted) setState(() => _hours = {});
    });
  }

  @override
  void dispose() {
    for (final c in [..._teamName.values, ..._shiftName.values]) {
      c.dispose();
    }
    _tick.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      for (final t in widget.teams) {
        await AttendanceService.saveTeam(t.key, _teamName[t.key]!.text,
            worksTogether: _worksTogether[t.key], detailedTracking: _detailed[t.key]);
      }
      for (final s in widget.shifts) {
        await AttendanceService.saveShift(s.key, _shiftName[s.key]!.text);
      }
      for (final e in (_hours ?? const <String, TeamHours>{}).entries) {
        final [team, shift] = e.key.split('/');
        await AttendanceService.saveTeamHours(team, shift, e.value);
      }
      if (mounted) attSnack(context, 'پاشەکەوت کرا ✅');
      widget.onChanged();
    } catch (e) {
      debugPrint('⚠️ att settings: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// "13:30" ← کاتژمێر؛ null = پاشگەزبوونەوە، '' = سڕینەوە
  Future<String?> _pick(String current, String label) async {
    final p = current.split(':');
    final initial = p.length == 2
        ? TimeOfDay(hour: int.tryParse(p[0]) ?? 6, minute: int.tryParse(p[1]) ?? 0)
        : const TimeOfDay(hour: 6, minute: 0);
    final t = await showTimePicker(
      context: context,
      initialTime: initial,
      // 🕐 ١٢ کاتژمێری (ب.ن / د.ن)، هەرچەندە ڕێکخستنی مۆبایل ٢٤ کاتژمێری بێت
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: child!,
      ),
      helpText: label,
      cancelText: 'پاشگەزبوونەوە',
      confirmText: 'باشە',
    );
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _timeButton(String value, String label, ValueChanged<String> onChanged, {Color? color}) => Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            foregroundColor: color,
            side: color == null ? null : BorderSide(color: color.withValues(alpha: 0.6)),
          ),
          onPressed: () async {
            final v = await _pick(value, label);
            if (v != null) setState(() => onChanged(v));
          },
          onLongPress: () => setState(() => onChanged('')),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(fontSize: AppText.xs)),
            Text(attPretty(value), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
          ]),
        ),
      );

  /// سەری بەشێک: ئایکۆن + ناونیشان + ڕوونکردنەوەی کورت
  Widget _head(IconData icon, Color color, String title, [String? hint]) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              if (hint != null) Text(hint, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
        ]),
      );

  Widget _box({required Widget child}) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(padding: const EdgeInsets.all(12), child: child),
      );

  List<Widget> _hoursChildren() {
    final hours = _hours;
    return [
                // ── ١. کاتی کار ──
                _head(Icons.schedule_rounded, AppColors.brand, 'کاتی کار',
                    'دەست لە کاتەکە بدە بۆ گۆڕین، پەنجەی لەسەر ڕابگرە بۆ سڕینەوە. کاتی عێراقە.'),
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.brand.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('• دەستپێک و کۆتایی: کاتی کار. دوای کۆتایی، ناردنی شوێنی کرێکار ڕادەوەستێت.',
                        style: TextStyle(fontSize: AppText.sm)),
                    Text('• کۆتا کاتی ئامادەنەبوون: دوای ئەم کاتە چاودێر ناتوانێت ئامادەنەبوون بنێرێت یان بیگۆڕێت. '
                        'بەتاڵ (—) واتە تا کۆتایی ڕۆژ.',
                        style: TextStyle(fontSize: AppText.sm, color: attRed)),
                  ]),
                ),
                if (hours == null)
                  const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
                else
                  for (final t in widget.teams)
                    _box(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Icon(Icons.groups_rounded, size: 18, color: AppColors.muted),
                          const SizedBox(width: 6),
                          Text(t.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                        ]),
                        for (final s in widget.shifts) ...[
                          const SizedBox(height: 8),
                          if (widget.shifts.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(s.name, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                            ),
                          Builder(builder: (_) {
                            final k = '${t.key}/${s.key}';
                            final h = hours[k] ?? const TeamHours();
                            return Row(children: [
                              _timeButton(h.start, 'دەستپێک', (v) => hours[k] = h.copyWith(start: v)),
                              const SizedBox(width: 6),
                              _timeButton(h.end, 'کۆتایی', (v) => hours[k] = h.copyWith(end: v)),
                              const SizedBox(width: 6),
                              _timeButton(h.deadline, 'کۆتا کاتی ئامادەنەبوون',
                                  (v) => hours[k] = h.copyWith(deadline: v),
                                  color: attRed),
                            ]);
                          }),
                        ],
                      ]),
                    ),
    ];
  }

  List<Widget> _teamChildren() => [
                // ── ٢. تیم و شەفت ──
                _head(Icons.groups_rounded, const Color(0xFF2F5597), 'تیم و شەفتەکان',
                    '«بەیەکەوە کار دەکەن» بۆ تیمێکی وەک کابیسەیە کە کرێکارەکانی لە یەک ئۆتۆمبێلدان. '
                    'ئەو تیمانە ئاگاداریی «دوو مۆبایل پێکەوە» یان بۆ نایەت.'),
                for (final t in widget.teams)
                  _box(
                    child: Column(children: [
                      TextField(
                        controller: _teamName[t.key],
                        decoration: const InputDecoration(
                            labelText: 'ناوی تیم',
                            prefixIcon: Icon(Icons.badge_outlined),
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        secondary: const Icon(Icons.airport_shuttle_rounded),
                        title: const Text('کرێکارەکانی بەیەکەوە کار دەکەن'),
                        value: _worksTogether[t.key] ?? false,
                        onChanged: (v) => setState(() => _worksTogether[t.key] = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        secondary: const Icon(Icons.route_rounded),
                        title: const Text('ڕێڕەوی ورد بەسەر کۆڵانەکاندا'),
                        subtitle: const Text('کرێکار و چاودێر؛ شۆفێر هەرگیز (ئامێری GPS ـی ئۆتۆمبێل هەیە)'),
                        value: _detailed[t.key] ?? true,
                        onChanged: (v) => setState(() => _detailed[t.key] = v),
                      ),
                    ]),
                  ),
                _box(
                  child: Column(children: [
                    for (final (i, s) in widget.shifts.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      TextField(
                        controller: _shiftName[s.key],
                        decoration: const InputDecoration(
                            labelText: 'ناوی شەفت',
                            prefixIcon: Icon(Icons.wb_twilight_rounded),
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                    ],
                  ]),
                ),
      ];

  Widget _saveBar() => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: FilledButton.icon(
                key: const Key('settings-save'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen), minimumSize: const Size.fromHeight(48)),
                onPressed: _saving || _hours == null ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded),
                label: const Text('پاشەکەوتکردنی کات، تیم و شەفتەکان'),
              ),
            ),
          ),
        ),
      );

  /// پەڕەیەکی جیا بۆ هەر بەشێک؛ بە گۆڕانی داتا نوێ دەبێتەوە
  void _openPage(String key, String title, List<Widget> Function() body, {bool save = false}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) => Scaffold(
            key: Key('settings-page-$key'),
            appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900))),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 20), children: body()),
              ),
            ),
            bottomNavigationBar: save ? _saveBar() : null,
          ),
        ),
      ),
    ));
  }

  Widget _tile(String key, IconData icon, Color color, String title, String sub, VoidCallback onTap) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          key: Key('settings-tile-$key'),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 128),
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration:
                      BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(icon, size: 21, color: color),
                ),
                const Spacer(),
                Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
              ]),
              const SizedBox(height: 16),
              Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, height: 1.3)),
              const SizedBox(height: 3),
              Text(sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.muted)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hours = _hours;
    final first = widget.teams.isEmpty || widget.shifts.isEmpty || hours == null
        ? null
        : hours['${widget.teams.first.key}/${widget.shifts.first.key}'];
    final hoursSub = hours == null
        ? 'بار دەبێت…'
        : first == null || first.start.isEmpty
            ? '${widget.teams.length} تیم'
            : '${widget.teams.first.name}: ${attPretty(first.start)} – ${attPretty(first.end)}';
    final together = _worksTogether.values.where((v) => v).length;
    final tiles = [
      _tile('hours', Icons.schedule_rounded, AppColors.brand, 'کاتی کار', hoursSub,
          () => _openPage('hours', 'کاتی کار', _hoursChildren, save: true)),
      _tile(
          'teams',
          Icons.groups_rounded,
          const Color(0xFF2F5597),
          'تیم و شەفتەکان',
          '${widget.teams.length} تیم • ${widget.shifts.length} شەفت'
              '${together > 0 ? ' • $together بەیەکەوە' : ''}',
          () => _openPage('teams', 'تیم و شەفتەکان', _teamChildren, save: true)),
      _tile('fines', Icons.gavel_rounded, attRed, 'هۆکارەکانی لێبڕین', 'هۆکار و بڕی ئامادە',
          () => _openPage('fines', 'هۆکارەکانی لێبڕین', () => const [FineReasonsCard()])),
      _tile('holidays', Icons.event_available_rounded, attGreen, 'پشووە فەرمییەکان', 'ڕۆژانی پشوو بە پارە',
          () => _openPage('holidays', 'پشووە فەرمییەکان', () => const [HolidaysCard()])),
      _tile('rate', Icons.currency_exchange_rounded, AppColors.warn, 'نرخی دۆلار', 'بۆ مووچەی بە دۆلار',
          () => _openPage('rate', 'نرخی دۆلار', () => const [ExchangeRateCard()])),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth.clamp(0, 880).toDouble() - 28;
      final cols = w >= 700 ? 3 : 2;
      final tw = (w - (cols - 1) * 10) / cols;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.brand.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Row(children: [
                  Icon(Icons.tune_rounded, color: AppColors.brand, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('دەست لە بەشێک بدە بۆ کردنەوەی. کات و تیمەکان بە دوگمەی پاشەکەوت پاشەکەوت دەبن؛ '
                        'ئەوانی تر یەکسەر.',
                        style: TextStyle(fontSize: AppText.sm)),
                  ),
                ]),
              ),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final t in tiles) SizedBox(width: tw, child: t),
              ]),
            ],
          ),
        ),
      );
    });
  }
}
