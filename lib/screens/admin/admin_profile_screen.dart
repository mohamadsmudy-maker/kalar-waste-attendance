// lib/screens/admin/admin_profile_screen.dart
//
// 👤 پرۆفایلی سەرپەرشتیار: ناو، ژمارەی مۆبایل، وەشانی ئەپ، گۆڕینی ناو و گۆڕینی پاسۆرد.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/auth_service.dart';
import '../attendance_widgets.dart' show attSnack;
import '../../theme.dart';
import '../../widgets/att_alert.dart';
import 'admin_security.dart';
import '../../widgets/app_sheet.dart';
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
        _toast(r == 'invalid' ? 'ناو دەبێت لە نێوان ٢ بۆ ٦٠ پیت بێت' : 'ڕێگەت پێنەدراوە');
      }
    } catch (_) {
      if (mounted) _toast('ناوەکە نەگۆڕدرا، ئینتەرنێتەکەت بپشکنە');
    }
  }

  @override
  Widget build(BuildContext context) {
    final initial = _name.trim().isEmpty ? '؟' : _name.trim().characters.first;
    return Scaffold(
      appBar: AppBar(title: const Text('پرۆفایلەکەم')),
      body: WideBody(maxWidth: 980, child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
        children: [
          Center(
            child: CircleAvatar(
              radius: 42,
              backgroundColor: AppColors.fill(AppColors.brand),
              child: Text(
                initial,
                style: TextStyle(
                  fontFamily: AppTheme.display,
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _name.isEmpty ? 'سەرپەرشتیار' : _name,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'سەرپەرشتیار',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 22),
          _Card(
            children: [
              ListTile(
                key: const Key('profile-rename'),
                leading: const Icon(Icons.badge_outlined),
                title: const Text('ناو'),
                subtitle: Text(_name.isEmpty ? '—' : _name),
                trailing: const Icon(Icons.edit_rounded, size: 20),
                onTap: _rename,
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.phone_iphone_rounded),
                title: const Text('ژمارەی مۆبایل (بۆ چوونەژوورەوە)'),
                subtitle: Text(
                  widget.phone.isEmpty ? '—' : widget.phone,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.end,
                ),
              ),
              if (widget.appBuild > 0) ...[
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('وەشانی ئەپ'),
                  subtitle: Text('${widget.appBuild}'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          _Card(
            children: [
              ListTile(
                key: const Key('profile-password'),
                leading: Icon(Icons.lock_reset_rounded, color: AppColors.brand),
                title: const Text('گۆڕینی پاسۆرد', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('پاسۆردی ئێستا و پاسۆردی نوێ دەنووسیت'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
              ),
              ListTile(
                key: const Key('profile-2fa'),
                leading: Icon(Icons.shield_rounded, color: AppColors.brand),
                title: const Text('پاراستنی دوو هەنگاو (2FA)', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('کۆدی Google Authenticator لە پاڵ پاسۆرد'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MfaSettingsScreen())),
              ),
            ],
          ),
          if (widget.onSignOut != null) ...[
            const SizedBox(height: 14),
            _Card(
              children: [
                ListTile(
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onSignOut!();
                  },
                  leading: Icon(Icons.logout_rounded, color: AppColors.absent),
                  title: Text(
                    'چوونەدەرەوە',
                    style: TextStyle(color: AppColors.absent, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ],
        ],
      )),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      boxShadow: AppColors.softShadow,
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      type: MaterialType.transparency,
      child: Column(children: children),
    ),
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
    appBar: AppBar(title: const Text('گۆڕینی پاسۆرد')),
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
