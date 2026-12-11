// Phone + one-time code sign-in (same accounts as the website: MSG91 sends the code when the server uses it).
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'push.dart';
import 'state.dart';
import 'ui.dart';

class SignInBox extends StatefulWidget {
  final String? phone; final String? name; final String? title; final String? sub;
  final void Function(Map<String, dynamic> d) onDone;
  const SignInBox({super.key, this.phone, this.name, this.title, this.sub, required this.onDone});
  @override
  State<SignInBox> createState() => _SignInBoxState();
}

class _SignInBoxState extends State<SignInBox> {
  final _ph = TextEditingController(), _otp = TextEditingController();
  bool _step2 = false, _busy = false; String _msg = ''; bool _ok = false; String _to = '';
  Map<String, dynamic>? _widget; String _reqId = ''; String _phone = ''; int _left = 0; Timer? _t;

  @override
  void initState() { super.initState(); final p = (widget.phone ?? '').replaceAll(RegExp(r'\D'), ''); if (p.length >= 10) _ph.text = p.substring(p.length - 10); }
  @override
  void dispose() { _t?.cancel(); super.dispose(); }

  void _count(int s) { _t?.cancel(); setState(() => _left = s); _t = Timer.periodic(const Duration(seconds: 1), (t) { if (!mounted) return; setState(() => _left--); if (_left <= 0) t.cancel(); }); }

  Future<void> _send() async {
    final p = _ph.text.replaceAll(RegExp(r'\D'), '');
    _phone = p.length > 10 ? p.substring(p.length - 10) : p;
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(_phone)) { setState(() { _msg = 'Enter a valid 10-digit mobile number.'; _ok = false; }); return; }
    setState(() { _busy = true; _msg = ''; });
    try {
      final d = await Api.call('auth_start', {'phone': _phone});
      _widget = (d['widget'] as Map?)?.cast<String, dynamic>();
      if (_widget != null) {
        _reqId = await Api.msg91Send(_widget!, _phone);
        final who = '${_widget!['sender'] ?? 'Verify'}';
        _to = 'Check WhatsApp on +91 $_phone: we’ve sent your dietO login code${who.toLowerCase() == 'dieto' ? '.' : ' from “$who”.'}';
      } else {
        _to = 'We sent a 6-digit code to +91 $_phone.';
      }
      setState(() { _step2 = true; if (d['test_code'] != null) { _msg = 'Test mode: your code is ${d['test_code']}'; _ok = true; } });
      _count((d['resend_in'] as num?)?.toInt() ?? 30);
    } catch (e) { setState(() { _msg = '$e'; _ok = false; }); }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _resend() async {
    if (_widget != null && _reqId.isNotEmpty) {
      try { await Api.msg91Retry(_widget!, _reqId); _count(30); setState(() { _msg = 'Code sent again.'; _ok = true; }); } catch (e) { setState(() { _msg = '$e'; _ok = false; }); }
    } else { await _send(); }
  }

  Future<void> _verify() async {
    final c = _otp.text.replaceAll(RegExp(r'\D'), '');
    if (c.length != 6) { setState(() { _msg = 'Enter the 6-digit code.'; _ok = false; }); return; }
    setState(() { _busy = true; _msg = ''; });
    try {
      Map<String, dynamic> d;
      if (_widget != null) {
        final at = await Api.msg91Verify(_widget!, _reqId, c);
        d = await Api.call('auth_widget', {'access_token': at, 'phone': _phone, 'name': widget.name ?? ''});
      } else {
        d = await Api.call('auth_verify', {'phone': _phone, 'code': c, 'name': widget.name ?? ''});
      }
      await AppState.I.signedInWith(d);
      Push.registerUser();
      widget.onDone(d);
    } catch (e) { setState(() { _msg = '$e'; _ok = false; }); }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.title != null) Text(widget.title!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      if (widget.sub != null) Padding(padding: const EdgeInsets.only(top: 4, bottom: 12), child: Sub(widget.sub!)),
      if (!_step2) ...[
        TextField(controller: _ph, keyboardType: TextInputType.phone, maxLength: 10, inputFormatters: [FilteringTextInputFormatter.digitsOnly], autofillHints: const [AutofillHints.telephoneNumberNational],
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600), onSubmitted: (_) => _send(),
            decoration: const InputDecoration(counterText: '', prefixText: '+91  ', hintText: '10-digit mobile number')),
        const SizedBox(height: 10),
        FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send code')),
      ] else ...[
        Text(_to, style: const TextStyle(color: C.ink2, fontSize: 14, height: 1.4)),
        const SizedBox(height: 10),
        TextField(controller: _otp, keyboardType: TextInputType.number, maxLength: 6, autofocus: true, textAlign: TextAlign.center, autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 8),
            decoration: const InputDecoration(counterText: '', hintText: '6-digit code'), onChanged: (v) { if (v.length == 6) _verify(); }),
        const SizedBox(height: 10),
        FilledButton(onPressed: _busy ? null : _verify, child: Text(_busy ? 'Checking…' : 'Verify & sign in')),
        Row(children: [
          TextButton(onPressed: () { _t?.cancel(); setState(() { _step2 = false; _otp.clear(); _msg = ''; }); }, child: const Text('Change number')),
          const Spacer(),
          TextButton(onPressed: _left > 0 || _busy ? null : _resend, child: Text(_left > 0 ? 'Resend in ${_left}s' : 'Resend code')),
        ]),
      ],
      if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg, style: TextStyle(color: _ok ? C.g700 : C.red, fontWeight: FontWeight.w600))),
    ]);
  }
}
