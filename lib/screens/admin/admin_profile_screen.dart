// lib/screens/admin/admin_profile_screen.dart
//
// 👤 پرۆفایلی سەرپەرشتیار: ناو، ژمارەی مۆبایل، وەشانی ئەپ، گۆڕینی ناو و گۆڕینی پاسۆرد.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/auth_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/att_alert.dart';
import 'admin_security.dart';
import '../../services/features.dart';
import '../../services/pickup_service.dart';
import '../../services/staff_tools.dart' show Equipment;
import '../../widgets/identity_qr.dart';
import '../receipts_screen.dart';
import '../worker/my_items_screen.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';

class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key, this.name = '', this.phone = '', this.appBuild = 0, this.onSignOut});

  final String name;
  final String phone;
  final int appBuild;
  final VoidCallback? onSignOut;

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
  late String _name = widget.name;

  /// کارمەندی بەستراو بەم ئەکاونتە (QR ـەکان)؛ null = هێشتا بار نەبووە یان نییە
  int? _staff;
  bool _staffLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  Future<void> _loadStaff() async {
    try {
      final s = await PickupService.staff();
      if (mounted) setState(() => _staff = s);
    } catch (e) {
      debugPrint('⚠️ my staff id: $e');
    } finally {
      if (mounted) setState(() => _staffLoaded = true);
    }
  }

  String get _who => _name.isEmpty ? 'سەرپەرشتیار' : _name;

  /// QR ـی «بۆ لایەنی تر»: ناوی لایەنەکە دەنووسێت (یان یەکێکی پێشوو هەڵدەبژێرێت)
  Future<void> _forOthers() async {
    var recent = const <String>[];
    try {
      recent = await PickupService.parties();
    } catch (_) {}
    if (!mounted) return;
    final c = TextEditingController();
    final party = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AttAlert(
            icon: Icon(Icons.groups_2_rounded, color: AppColors.brand, size: 32),
            title: const Text('بۆ کام لایەن وەری دەگریت؟'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                key: const Key('pickup-party'),
                controller: c,
                autofocus: true,
                maxLength: 120,
                onChanged: (_) => set(() {}),
                onSubmitted: (v) {
                  if (v.trim().length >= 2) Navigator.pop(ctx, v.trim());
                },
                decoration: const InputDecoration(
                  labelText: 'ناوی لایەن',
                  hintText: 'نموونە: نوسینگەی سەرۆکی شارەوانی',
                  border: OutlineInputBorder(),
                ),
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('پێشوو:', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final r in recent.take(8))
                    ActionChip(label: Text(r), onPressed: () => Navigator.pop(ctx, r)),
                ]),
              ],
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
              FilledButton(
                key: const Key('pickup-make'),
                onPressed: c.text.trim().length < 2 ? null : () => Navigator.pop(ctx, c.text.trim()),
                child: const Text('QR دروست بکە'),
              ),
            ],
          ),
        ),
      ),
    );
    if (party == null || !mounted) return;
    try {
      final r = await PickupService.ticket(party);
      if (!mounted) return;
      if (r is! (int, String)) return _toast('$r');
      final (id, name) = r;
      await showQrWindow(
        context,
        title: 'بۆ: $name',
        subtitle: 'وەرگر: $_who',
        icon: Icons.groups_2_rounded,
        data: pickupCode(id),
        code: pickupNumber(id),
        note: 'لە مەخزەن نیشانی بدە: کەرەستەکە بە ناوی تۆوە و بۆ «$name» تۆمار دەکرێت. '
            'تا ٣٠ ڕۆژ کار دەکات؛ هەمان لایەن هەمان QR ـی هەیە.',
      );
    } catch (e) {
      if (mounted) _toast(friendlyError(e, 'QR دروست نەبوو، ئینتەرنێتەکەت بپشکنە'));
    }
  }

  Future<void> _openItems() async {
    try {
      final items = await Equipment.mine();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyItemsScreen(items: items, loader: Equipment.mine)));
    } catch (e) {
      if (mounted) _toast(friendlyError(e, 'کەرەستەکان بار نەبوون'));
    }
  }

  /// QR ـەکان، وەرگرتنەکان و کەرەستەکانی خۆی
  Widget _qrPanel() {
    final s = _staff;
    return ProPanel(
      title: 'QR بۆ وەرگرتنی کەرەستە',
      icon: Icons.qr_code_2_rounded,
      children: [
        if (!_staffLoaded)
          const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
        else if (s == null)
          ProLinkTile(
            key: const Key('profile-no-staff'),
            icon: Icons.link_off_rounded,
            title: 'ئەکاونتەکەت بە تۆماری کارمەندێکەوە نەبەستراوە',
            subtitle: 'بۆ ئەوەی QR ـت هەبێت، ئەکاونتەکەت بە تۆماری کارمەندەکەتەوە ببەستەرەوە',
            trailing: const SizedBox.shrink(),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: QrTile(
              inkKey: const Key('profile-qr-self'),
              data: identityCode(s),
              title: 'بۆ خۆم',
              text: 'کەرەستە بۆ خۆت لە مەخزەن وەردەگریت',
              code: identityNumber(s),
              onTap: () => showIdentityQr(context, workerId: s, name: _who, sub: 'بۆ خۆم'),
            ),
          ),
          if (FeatureService.current.value.pickupQr)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: QrTile(
              inkKey: const Key('profile-qr-others'),
              data: 'KP',
              title: 'بۆ لایەنی تر',
              text: 'ناوی ئەو لایەنە دەنووسیت کە داوای کەرەستەی کردووە '
                  '(${FeatureService.current.value.pickupQrDays} ڕۆژ کار دەکات)',
              code: 'KP-…',
              accent: AppColors.warn,
              onTap: _forOthers,
            ),
            ),
          ProLinkTile(
            key: const Key('profile-receipts'),
            icon: Icons.move_to_inbox_rounded,
            title: 'وەرگرتنەکانم',
            subtitle: 'ئەوەی بە ناوی تۆوە درا: «وەرمگرت» یان «نا»',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceiptsScreen())),
          ),
          ProLinkTile(
            key: const Key('profile-items'),
            icon: Icons.inventory_2_rounded,
            title: 'کەرەستەکانم',
            subtitle: 'ئەوەی لای تۆیە (بۆ خۆت و بۆ لایەنی تر)',
            onTap: _openItems,
          ),
        ],
      ],
    );
  }

  void _toast(String m, {bool ok = false}) => attSnack(context, m, ok: ok);

  Future<void> _rename() async {
    final c = TextEditingController(text: _name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AttAlert(
        title: const Text('گۆڕینی ناو'),
        content: TextField(
          key: const Key('profile-name'),
          controller: c,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'ناو'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('پاشەکەوتکردن')),
        ],
      ),
    );
    if (name == null || !mounted) return;
    try {
      final r = await AttendanceService.setMyName(name);
      if (!mounted) return;
      if (r == 'ok') {
        setState(() => _name = name.trim().replaceAll(RegExp(r'\s+'), ' '));
        _toast('ناوەکە گۆڕدرا', ok: true);
      } else {
        _toast(r == 'invalid' ? 'ناو دەبێت لە نێوان 2 بۆ 60 پیت بێت' : 'ڕێگەت پێنەدراوە');
      }
    } catch (_) {
      if (mounted) _toast('ناوەکە نەگۆڕدرا، ئینتەرنێتەکەت بپشکنە');
    }
  }

  void _signOut() {
    Navigator.of(context).pop();
    widget.onSignOut!();
  }

  /// کارتی ناسنامە: پیتی یەکەم، ناو، پلە و ژمارەی مۆبایل
  Widget _identity() {
    final initial = _name.trim().isEmpty ? '؟' : _name.trim().characters.first;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Stack(children: [
        // نیشانەی ئاوی کاڵ
        const PositionedDirectional(
          end: -46,
          bottom: -46,
          child: Opacity(opacity: .06, child: ExcludeSemantics(child: AppEmblem(size: 220, white: true))),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 92,
                height: 92,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .08),
                  border: Border.all(color: AppColors.gold, width: 2.5),
                ),
                child: Text(
                  initial,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontFamily: AppTheme.display, color: Colors.white, fontSize: 38, height: 1.2, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _name.isEmpty ? 'سەرپەرشتیار' : _name,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(AppRadius.sm)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.verified_user_rounded, size: 16, color: AppColors.brandDeep),
                  SizedBox(width: 6),
                  Text('سەرپەرشتیار', style: TextStyle(color: AppColors.brandDeep, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                ]),
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), minimumSize: const Size.fromHeight(46)),
              onPressed: _rename,
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text('گۆڕینی ناو'),
            ),
          ]),
        ),
      ]),
    );
  }

  /// زانیاری، پاراستن (و چوونەدەرەوە، ئەگەر لە پەڕەکەدا بێت). fill = هاوبەرزی کارتی ناسنامەکە
  List<Widget> _panels({bool fill = false}) => [
        ProPanel(
          title: 'زانیاری هەژمار',
          icon: Icons.badge_rounded,
          fill: fill,
          children: [
            ProLinkTile(
              key: const Key('profile-rename'),
              icon: Icons.person_rounded,
              title: 'ناو',
              subtitle: _name.isEmpty ? '—' : _name,
              trailing: Icon(Icons.edit_rounded, size: 20, color: AppColors.muted),
              onTap: _rename,
            ),
            ProLinkTile(
              icon: Icons.phone_iphone_rounded,
              title: 'ژمارەی مۆبایل',
              subtitle: 'بۆ چوونەژوورەوە بەکاردێت',
              trailing: Text(widget.phone.isEmpty ? '—' : widget.phone,
                  textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
            ),
            if (widget.appBuild > 0)
              ProLinkTile(
                icon: Icons.system_update_rounded,
                title: 'وەشانی ئەپ',
                trailing: ProTag('${widget.appBuild}'),
              ),
          ],
        ),
        ProPanel(
          title: 'پاراستنی هەژمار',
          icon: Icons.shield_rounded,
          fill: fill,
          children: [
            ProLinkTile(
              key: const Key('profile-password'),
              icon: Icons.lock_reset_rounded,
              title: 'گۆڕینی پاسۆرد',
              subtitle: 'پاسۆردی ئێستا و پاسۆردی نوێ دەنووسیت',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
            ),
            ProLinkTile(
              key: const Key('profile-2fa'),
              icon: Icons.phonelink_lock_rounded,
              title: 'پاراستنی دوو هەنگاو (2FA)',
              subtitle: 'کۆدی Google Authenticator لە پاڵ پاسۆرد',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MfaSettingsScreen())),
            ),
          ],
        ),
        _qrPanel(),
        if (widget.onSignOut != null)
          ProPanel(children: [
            ProLinkTile(icon: Icons.logout_rounded, title: 'چوونەدەرەوە', danger: true, trailing: const SizedBox.shrink(), onTap: _signOut),
          ]),
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: ProBar(title: const ProBarTitle('پرۆفایلەکەم', subtitle: 'ناو، پاسۆرد و پاراستنی هەژمار')),
        body: LayoutBuilder(builder: (context, c) {
          Widget stack(List<Widget> l, double gap) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, w) in l.indexed) ...[if (i > 0) SizedBox(height: gap), w],
              ]);
          // کۆمپیوتەر: ناسنامە، زانیاری و پاراستن هاوبەرزن لە یەک ڕیزدا
          if (c.maxWidth >= 1100) {
            final all = _panels(fill: true);
            return ProPage(children: [
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: 340, child: _identity()),
                  for (final w in all.take(2)) ...[const SizedBox(width: 16), Expanded(child: w)],
                ]),
              ),
              for (final w in _panels().skip(2)) ...[const SizedBox(height: 16), w],
            ]);
          }
          if (c.maxWidth >= 760) {
            return ProPage(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 300, child: _identity()),
                const SizedBox(width: 16),
                Expanded(child: stack(_panels(), 16)),
              ]),
            ]);
          }
          return ProPage(maxWidth: 620, children: [_identity(), const SizedBox(height: 14), stack(_panels(), 14)]);
        }),
      );
}

/// 🔑 گۆڕینی پاسۆردی خۆی
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.change});

  /// بۆ تاقیکردنەوە؛ بە بنەڕەت AuthService.changePassword
  final Future<String> Function(String current, String next)? change;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _error;

  static const minLength = 8;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cur = _current.text, next = _next.text;
    String? err;
    if (cur.isEmpty) {
      err = 'پاسۆردی ئێستا بنووسە';
    } else if (next.length < minLength) {
      err = 'پاسۆردی نوێ دەبێت لانیکەم $minLength پیت یان ژمارە بێت';
    } else if (next != _again.text) {
      err = 'پاسۆردی نوێ و دووبارەکەی وەک یەک نین';
    } else if (next == cur) {
      err = 'پاسۆردی نوێ دەبێت جیاواز بێت لە پاسۆردی ئێستا';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await (widget.change ?? AuthService.changePassword)(cur, next);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == 'ok') {
      attSnack(context, 'پاسۆردەکەت گۆڕدرا. جاری داهاتوو بە پاسۆردە نوێیەکە وەرە ژوورەوە.');
      Navigator.of(context).pop(true);
      return;
    }
    setState(
      () => _error = switch (r) {
        'wrong' => 'پاسۆردی ئێستا هەڵەیە',
        'same' => 'پاسۆردی نوێ دەبێت جیاواز بێت لە پاسۆردی ئێستا',
        'weak' => 'ئەم پاسۆردە لاوازە یان ئاسانە، پاسۆردێکی تر هەڵبژێرە',
        _ => 'پاسۆرد نەگۆڕدرا، ئینتەرنێتەکەت بپشکنە و دووبارە هەوڵ بدە',
      },
    );
  }

  Widget _field(TextEditingController c, String label, String key, {bool last = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key(key),
      controller: c,
      obscureText: !_show,
      enabled: !_busy,
      textDirection: TextDirection.ltr,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      onSubmitted: last ? (_) => _save() : null,
      decoration: InputDecoration(labelText: label, prefixIcon: const Icon(Icons.lock_outline_rounded)),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ProBar(title: const ProBarTitle('گۆڕینی پاسۆرد')),
    body: WideBody(maxWidth: 980, child: ListView(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 32),
      children: [
        _field(_current, 'پاسۆردی ئێستا', 'pw-current'),
        _field(_next, 'پاسۆردی نوێ', 'pw-new'),
        _field(_again, 'دووبارەکردنەوەی پاسۆردی نوێ', 'pw-again', last: true),
        CheckboxListTile(
          value: _show,
          onChanged: _busy ? null : (v) => setState(() => _show = v ?? false),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('پیشاندانی پاسۆرد'),
        ),
        Text(
          'لانیکەم $minLength پیت یان ژمارە. پاسۆردێک هەڵبژێرە کە کەس نەیزانێت، '
          'چونکە سەرپەرشتیار دەسەڵاتی هەموو سیستەمەکەی هەیە.',
          style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.6),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            key: const Key('pw-error'),
            style: TextStyle(color: AppColors.absent, fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          key: const Key('pw-save'),
          onPressed: _busy ? null : _save,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.check_rounded),
          label: const Text('گۆڕینی پاسۆرد'),
        ),
      ],
    )),
  );
}
