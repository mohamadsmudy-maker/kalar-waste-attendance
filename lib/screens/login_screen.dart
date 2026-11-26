// lib/screens/login_screen.dart
//
// چوونەژوورەوە / دروستکردنی ئەکاونت بە ژمارەی مۆبایل و پاسۆرد.
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/features.dart';
import 'attendance_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _hide = true;

  @override
  void initState() {
    super.initState();
    FeatureService.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = AuthService.normalizePhone(_phone.text);
    if (phone == null) {
      attSnack(context, 'ژمارەی مۆبایل دروست نییە (وەک 07701234567)', ok: false);
      return;
    }
    if (_password.text.length < 6) {
      attSnack(context, 'پاسۆرد دەبێت لانیکەم ٦ پیت بێت', ok: false);
      return;
    }
    if (_register && _name.text.trim().length < 2) {
      attSnack(context, 'ناوت بنووسە', ok: false);
      return;
    }
    setState(() => _busy = true);
    try {
      if (_register) {
        await AuthService.signUp(phone, _password.text, _name.text);
      } else {
        await AuthService.signIn(phone, _password.text);
      }
    } catch (e) {
      debugPrint('⚠️ auth: $e');
      if (mounted) attSnack(context, AuthService.message(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.cleaning_services_rounded, size: 72, color: attGreen),
                      const SizedBox(height: 12),
                      const Text('غیاباتی کرێکاران',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                      const Text('بەڕێوەبەرایەتی خۆڵ و خاشاکی کەلار', textAlign: TextAlign.center),
                      const SizedBox(height: 28),
                      if (_register) ...[
                        TextField(
                          controller: _name,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          decoration: const InputDecoration(
                              labelText: 'ناوی تەواو', prefixIcon: Icon(Icons.person_rounded), border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        decoration: const InputDecoration(
                          labelText: 'ژمارەی مۆبایل',
                          hintText: '07701234567',
                          prefixIcon: Icon(Icons.phone_rounded),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: _hide,
                        textDirection: TextDirection.ltr,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'پاسۆرد',
                          prefixIcon: const Icon(Icons.lock_rounded),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _hide = !_hide),
                            icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: attGreen),
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(_register ? 'دروستکردنی ئەکاونت' : 'چوونەژوورەوە',
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (FeatureService.current.value.signup || _register)
                      TextButton(
                        onPressed: _busy ? null : () => setState(() => _register = !_register),
                        child: Text(_register ? 'ئەکاونتم هەیە — چوونەژوورەوە' : 'ئەکاونتم نییە — دروستکردنی ئەکاونت'),
                      ),
                      if (_register)
                        const Text(
                          'دوای دروستکردنی ئەکاونت، بەڕێوەبەر دەبێت تۆ وەک چاودێری تیمەکەت دابنێت.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
