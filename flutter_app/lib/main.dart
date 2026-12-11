import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'engine.dart';
import 'me.dart';
import 'plan.dart';
import 'progress.dart';
import 'push.dart';
import 'signin.dart';
import 'state.dart';
import 'today.dart';
import 'ui.dart';
import 'web.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark));
  await Future.wait([Engine.load(), AppState.I.init()]);
  runApp(const DietoApp());
  unawaited(Push.init().then((_) { if (AppState.I.signedIn) Push.registerUser(); if (AppState.I.dtoken.isNotEmpty) Push.registerDietician(AppState.I.dtoken); }));
}

class DietoApp extends StatelessWidget {
  const DietoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'dietO',
        debugShowCheckedModeBanner: false,
        theme: dietoTheme(),
        navigatorKey: navKey,
        scaffoldMessengerKey: messengerKey,
        routes: {'/recipes': (_) => const RecipesScreen()},
        home: const Root(),
      );
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  final s = AppState.I;
  int tab = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_changed);
    Push.open = _openUrl;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (Push.pendingUrl != null && Push.pendingUrl!.isNotEmpty) { final u = Push.pendingUrl!; Push.pendingUrl = null; _openUrl(u); } });
    _refresh();
    _t = Timer.periodic(const Duration(seconds: 60), (_) => _refresh());
    _dailyPing();
    _syncFromServer();
  }

  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); s.removeListener(_changed); _t?.cancel(); super.dispose(); }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) { if (st == AppLifecycleState.resumed) { _refresh(); if (mounted) setState(() {}); } }

  void _changed() { if (mounted) setState(() {}); }

  Future<void> _refresh() async {
    if (!s.signedIn) return;
    try { final r = await Api.call('inbox'); final n = (r['unread'] as num?)?.toInt() ?? 0; if (n != s.unread) { s.unread = n; _changed(); } } catch (_) {}
  }

  /// Signed in but the phone has no plan (or an older one): fetch the saved plan for this number.
  Future<void> _syncFromServer() async {
    if (!s.signedIn) return;
    try {
      final d = await Api.call('me');
      if (d['plan'] is Map) {
        final p = (d['plan'] as Map).cast<String, dynamic>(); if (d['code'] != null) p['code'] = d['code'];
        if (!s.hasPlan || '${s.plan!['savedAt'] ?? ''}'.compareTo('${p['savedAt'] ?? ''}') < 0) await s.setPlan(p, sync: false);
      }
    } catch (_) {}
  }

  void _dailyPing() { if (s.hasPlan) s.ping(); }

  /// Links from notifications and the inbox: '/app/…' are native tabs, everything else is a dieto.health page.
  void _openUrl(String url) {
    final ctx = navKey.currentContext; if (ctx == null) return;
    if (url.startsWith('/app/')) {
      final h = url.contains('#') ? url.substring(url.indexOf('#') + 1) : '';
      setState(() => tab = {'week': 1, 'progress': 3, 'me': 4}[h] ?? 0);
      navKey.currentState?.popUntil((r) => r.isFirst);
      return;
    }
    openWeb(ctx, url, title: url.startsWith('/dietician') ? 'Dietician' : url.startsWith('/consult') ? 'Dietician chat' : 'dietO');
  }

  Widget _bell() => s.signedIn
      ? IconButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => InboxScreen(open: _openUrl))).then((_) => setState(() {})),
          icon: Badge(isLabelVisible: s.unread > 0, label: Text('${s.unread > 9 ? '9+' : s.unread}'), child: const Icon(Icons.notifications_rounded, color: Colors.white)))
      : const SizedBox();

  @override
  Widget build(BuildContext context) {
    if (!s.hasPlan) return const Onboard();
    final bell = _bell();
    final pages = [TodayScreen(bell: bell), WeekScreen(bell: bell), const SizedBox(), ProgressScreen(bell: bell), MeScreen(bell: bell)];
    return Scaffold(
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) { if (i == 2) { openWeb(context, '/consult/', title: 'Dietician chat'); return; } setState(() => tab = i); },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today_rounded, color: C.g700), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.calendar_view_week_outlined), selectedIcon: Icon(Icons.calendar_view_week_rounded, color: C.g700), label: 'Plan'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline_rounded), selectedIcon: Icon(Icons.chat_bubble_rounded, color: C.g700), label: 'Dietician'),
          NavigationDestination(icon: Icon(Icons.show_chart_rounded), selectedIcon: Icon(Icons.insights_rounded, color: C.g700), label: 'Progress'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded, color: C.g700), label: 'Me'),
        ],
      ),
    );
  }
}

/* ---------- first open: take the diet test, sign in, or use an app code ---------- */
class Onboard extends StatefulWidget {
  const Onboard({super.key});
  @override
  State<Onboard> createState() => _OnboardState();
}

class _OnboardState extends State<Onboard> {
  bool _code = false, _busy = false; String _msg = ''; String _noPlan = '';
  final _c = TextEditingController();

  Future<void> _restore() async {
    final code = _c.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (code.length < 6) { setState(() => _msg = 'Please enter your 8-character app code.'); return; }
    setState(() { _busy = true; _msg = 'Opening your plan…'; });
    try {
      final d = await Api.leadJson('restore', {'code': code});
      if (d['plan'] is! Map) throw ApiError('');
      final p = (d['plan'] as Map).cast<String, dynamic>(); p['code'] = d['code'];
      await AppState.I.setPlan(p, sync: false); AppState.I.ping();
    } catch (_) { setState(() => _msg = 'We couldn’t find that code. Check it in your plan email.'); }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(24, 30, 24, 30), children: [
        Center(child: Image.asset('assets/logo.png', height: 52)),
        const SizedBox(height: 26),
        const Text('Your diet plan, in your pocket', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -.4)),
        const SizedBox(height: 10),
        const Text('Take the free 2-minute diet test to build your plan, or sign in to open the plan you already have.', textAlign: TextAlign.center, style: TextStyle(color: C.ink2, fontSize: 15, height: 1.5)),
        const SizedBox(height: 22),
        FilledButton.icon(icon: const Icon(Icons.auto_awesome_rounded), label: const Text('Take the free diet test'), onPressed: () => openWeb(context, '/?start=1&from=app', title: 'Free diet test')),
        const Padding(padding: EdgeInsets.symmetric(vertical: 22), child: Row(children: [Expanded(child: Divider()), Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('ALREADY HAVE A PLAN?', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.mute, letterSpacing: .6))), Expanded(child: Divider())])),
        if (_noPlan.isEmpty)
          SignInBox(sub: 'Sign in with the mobile number you used for the diet test.', onDone: (d) {
            if (d['plan'] == null) setState(() => _noPlan = 'You’re signed in, but we didn’t find a plan for this number yet. Take the free diet test to build one.');
          })
        else Text(_noPlan, style: const TextStyle(color: C.ink2, height: 1.5)),
        TextButton(onPressed: () => setState(() => _code = !_code), child: const Text('Have an app code instead?')),
        if (_code) ...[
          TextField(controller: _c, textCapitalization: TextCapitalization.characters, textAlign: TextAlign.center, style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(hintText: 'App code, e.g. K7Q2MD9P'), onSubmitted: (_) => _restore()),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _busy ? null : _restore, child: const Text('Open my plan')),
          if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg, textAlign: TextAlign.center, style: const TextStyle(color: C.ink2))),
        ],
        const SizedBox(height: 24),
        Center(child: TextButton(onPressed: () => openWeb(context, '/dietician/', title: 'Dietician'), child: const Text('Are you a dietO dietician? Sign in here', style: TextStyle(color: C.mute, fontWeight: FontWeight.w700)))),
      ])),
    );
  }
}
