// Screens that still run as dieto.health pages inside the app (dietician chat, payments, the diet test, the
// dietician dashboard). The app passes its sign-in to the page, and takes back a new plan or a dietician sign-in.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'api.dart';
import 'push.dart';
import 'state.dart';
import 'ui.dart';

Future<T?> openWeb<T>(BuildContext context, String path, {String title = 'dietO'}) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => WebScreen(path: path, title: title)));

class WebScreen extends StatefulWidget {
  final String path; final String title;
  const WebScreen({super.key, required this.path, this.title = 'dietO'});
  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  late final WebViewController _c;
  int _progress = 0;
  bool _injected = false, _done = false;
  Timer? _poll;
  final _s = AppState.I;

  bool get _isTest => widget.path == '/' || widget.path.startsWith('/?') || widget.path.startsWith('/test');

  @override
  void initState() {
    super.initState();
    final url = widget.path.startsWith('http') ? widget.path : '$kBase${widget.path}';
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(C.bg)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) { if (mounted) setState(() => _progress = p); },
        onNavigationRequest: (req) async {
          final u = Uri.parse(req.url);
          // phone links, WhatsApp, email and other sites open outside the app
          if (u.scheme != 'https' || (u.host != 'dieto.health' && u.host != 'www.dieto.health')) {
            if (u.host.contains('cashfree') || u.host.contains('razorpay')) return NavigationDecision.navigate; // payment pages stay inside
            launchUrl(u, mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          }
          // the website wants to show its own app page: the plan is ready, so come back to the native app
          if (u.path == '/app/' || u.path.startsWith('/app/index')) { await _takePlan(); if (mounted) Navigator.of(context).maybePop(true); return NavigationDecision.prevent; }
          return NavigationDecision.navigate;
        },
        onPageFinished: (_) => _afterLoad(),
      ))
      ..loadRequest(Uri.parse(url));
    if (_isTest) _poll = Timer.periodic(const Duration(seconds: 3), (_) => _takePlan(silent: true));
  }

  @override
  void dispose() { _poll?.cancel(); super.dispose(); }

  Future<String?> _ls(String key) async {
    try {
      final r = await _c.runJavaScriptReturningResult('localStorage.getItem(${jsonEncode(key)}) || ""');
      var s = '$r';
      if (s.startsWith('"')) s = jsonDecode(s) as String;   // Android returns a JSON string
      return s.isEmpty || s == 'null' ? null : s;
    } catch (_) { return null; }
  }

  Future<void> _afterLoad() async {
    // carry the app's sign-in into the page once, so the person isn't asked to sign in again
    if (!_injected && _s.signedIn) {
      _injected = true;
      final have = await _ls('dieto_user');
      if (have == null) {
        final v = jsonEncode({'token': _s.token, 'user': _s.user});
        await _c.runJavaScript('try{localStorage.setItem("dieto_user",${jsonEncode(v)});location.reload();}catch(e){}');
        return;
      }
    }
    // a dietician signed in on the dashboard: remember it so dietician alerts reach this phone
    if (widget.path.startsWith('/dietician')) {
      final dt = await _ls('dieto_dtoken');
      if (dt != null) {
        final t = dt.startsWith('"') ? jsonDecode(dt) as String : dt;
        if (t != _s.dtoken) { await _s.setDietician(t); Push.registerDietician(t); }
      }
    }
    // a person signed in on a page (e.g. chat) but not in the app yet: take that sign-in too
    if (!_s.signedIn) {
      final u = await _ls('dieto_user');
      if (u != null) { try { final d = (jsonDecode(u) as Map).cast<String, dynamic>(); if (d['token'] != null) { await _s.signedInWith(d); Push.registerUser(); } } catch (_) {} }
    }
  }

  Future<void> _takePlan({bool silent = false}) async {
    if (_done) return;
    final raw = await _ls('dieto_plan');
    if (raw == null) return;
    try {
      final p = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (p['WEEK'] is! List || p['R'] is! Map) return;
      if (_s.hasPlan && '${_s.plan!['savedAt']}' == '${p['savedAt']}') return;
      if (silent && !(p['code'] ?? '').toString().isNotEmpty) return;   // still building: wait until it's saved
      _done = true;
      await _s.setPlan(p, sync: false);
      _s.ping();
      if (silent && mounted) Navigator.of(context).maybePop(true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _c.canGoBack()) { _c.goBack(); } else if (context.mounted) { Navigator.of(context).pop(_done); }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop(_done)),
            bottom: _progress < 100 ? PreferredSize(preferredSize: const Size.fromHeight(3), child: LinearProgressIndicator(value: _progress / 100, minHeight: 3, color: C.lime, backgroundColor: C.g900)) : null),
        body: SafeArea(top: false, child: WebViewWidget(controller: _c)),
      ),
    );
  }
}
