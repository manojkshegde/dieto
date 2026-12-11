// Everything the app keeps on the phone (plan, meal ticks, water, weights, sign-in) and its sync with the server.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'engine.dart';

String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseYmd(String? s) {
  final p = (s ?? '').split('-');
  if (p.length != 3) return DateTime.now();
  return DateTime(int.tryParse(p[0]) ?? 2026, int.tryParse(p[1]) ?? 1, int.tryParse(p[2]) ?? 1);
}
int dayDiff(DateTime a, DateTime b) => DateTime(b.year, b.month, b.day).difference(DateTime(a.year, a.month, a.day)).inHours ~/ 24;
String mstate(dynamic v) => v == true || v == 'done' ? 'done' : v == 'skip' ? 'skip' : v == 'swap' ? 'swap' : '';

class AppState extends ChangeNotifier {
  static final AppState I = AppState();
  late SharedPreferences _sp;

  J? user;            // {id, phone, name, email}
  String token = '';
  J? plan;            // same shape as the website's saved plan: {name, phone, start, code, A, R, WEEK, ...}
  Map<String, dynamic> log = {};   // 'YYYY-MM-DD' -> {done: {slot: 'done'|'skip'|'swap'}, water: n}
  List<J> weights = [];            // [{d, kg}]
  int unread = 0;
  String dtoken = '';              // dietician session (from the dashboard), for dietician push alerts

  bool get signedIn => token.isNotEmpty;
  bool get hasPlan => plan != null && plan!['WEEK'] is List && plan!['R'] is Map;
  J get R => (plan!['R'] as Map).cast<String, dynamic>();
  J get A => ((plan!['A'] ?? {}) as Map).cast<String, dynamic>();
  List<List<J>> get week => (plan!['WEEK'] as List).map((d) => (d as List).map((x) => (x as Map).cast<String, dynamic>()).toList()).toList();
  bool get hideNums => R['hideNums'] == true;
  String get firstName => '${plan?['name'] ?? user?['name'] ?? ''}'.trim().split(RegExp(r'\s+')).first;

  Future<void> init() async {
    _sp = await SharedPreferences.getInstance();
    J? rd(String k) { final s = _sp.getString(k); if (s == null) return null; try { return (jsonDecode(s) as Map).cast<String, dynamic>(); } catch (_) { return null; } }
    final u = rd('dieto_user');
    if (u != null) { token = '${u['token'] ?? ''}'; user = (u['user'] as Map?)?.cast<String, dynamic>(); }
    plan = rd('dieto_plan');
    log = rd('dieto_log') ?? {};
    try { weights = ((jsonDecode(_sp.getString('dieto_weights') ?? '[]') as List)).map((e) => (e as Map).cast<String, dynamic>()).toList(); } catch (_) {}
    dtoken = _sp.getString('dieto_dtoken') ?? '';
    Api.userToken = token;
    Api.onSignedOut = () { token = ''; user = null; Api.userToken = ''; _sp.remove('dieto_user'); notifyListeners(); };
  }

  /* ---------- sign-in ---------- */
  Future<void> signedInWith(J d) async {
    token = '${d['token']}'; user = (d['user'] as Map).cast<String, dynamic>(); Api.userToken = token;
    await _sp.setString('dieto_user', jsonEncode({'token': token, 'user': user}));
    if (d['plan'] is Map) {
      final p = (d['plan'] as Map).cast<String, dynamic>();
      if (d['code'] != null) p['code'] = d['code'];
      if (!hasPlan || '${plan?['savedAt'] ?? ''}'.compareTo('${p['savedAt'] ?? ''}') < 0) await setPlan(p, sync: false);
    }
    notifyListeners();
    ping({'app_installed': 'Yes'});
  }

  Future<void> signOut(String deviceToken) async {
    try { await Api.call('logout', {'_dev': deviceToken}).timeout(const Duration(seconds: 5)); } catch (_) {}
    token = ''; user = null; Api.userToken = ''; plan = null; log = {}; weights = []; dtoken = '';
    for (final k in _sp.getKeys().where((k) => k.startsWith('dieto_') && k != 'dieto_push_token').toList()) { await _sp.remove(k); }
    notifyListeners();
  }

  Future<void> setDietician(String t) async { dtoken = t; await _sp.setString('dieto_dtoken', t); }

  /* ---------- plan ---------- */
  Future<void> setPlan(J p, {bool sync = true}) async {
    plan = p;
    await _sp.setString('dieto_plan', jsonEncode(p));
    notifyListeners();
    if (sync) savePlan();
  }

  Timer? _saveT;
  void savePlan() {
    if (plan == null) return;
    plan!['savedAt'] = DateTime.now().toUtc().toIso8601String();
    _sp.setString('dieto_plan', jsonEncode(plan));
    notifyListeners();
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 800), () async {
      try {
        final d = await Api.leadJson('save', {'phone': plan!['phone'], 'code': plan!['code'] ?? '', 'plan': plan});
        if (d['code'] != null && d['code'] != plan!['code']) { plan!['code'] = d['code']; _sp.setString('dieto_plan', jsonEncode(plan)); notifyListeners(); }
      } catch (_) {}
    });
  }

  /// A small "last seen" record for the dashboard (same as the website app's ping).
  void ping([J extra = const {}]) {
    final ph = '${plan?['phone'] ?? user?['phone'] ?? ''}';
    if (ph.isEmpty) return;
    Api.lead('', {'phone': '+91$ph', 'last_seen': DateTime.now().toUtc().toIso8601String(), 'app_installed': 'Yes', ...extra}).then((_) {}, onError: (_) {});
  }

  int get todayIdx { final n = dayDiff(parseYmd('${plan!['start']}'), DateTime.now()); return ((n % 7) + 7) % 7; }
  DateTime dateFor(int i) => DateTime.now().add(Duration(days: i - todayIdx));
  J dayLog(String d) { final l = (log[d] as Map?)?.cast<String, dynamic>(); return l ?? {'done': <String, dynamic>{}, 'water': 0}; }

  void setMeal(String d, String slot, String st) {
    final l = dayLog(d); final done = Map<String, dynamic>.from((l['done'] as Map?) ?? {});
    if (st.isEmpty) { done.remove(slot); } else { done[slot] = st; }
    l['done'] = done; log[d] = l; _sp.setString('dieto_log', jsonEncode(log)); notifyListeners(); syncProgress();
  }

  void setWater(String d, int glasses) {
    final l = dayLog(d); l['water'] = glasses; log[d] = l; _sp.setString('dieto_log', jsonEncode(log)); notifyListeners(); syncProgress();
  }

  void saveWeights() { _sp.setString('dieto_weights', jsonEncode(weights)); notifyListeners(); syncProgress(); }

  Timer? _progT;
  void syncProgress() {
    if (!signedIn) return;
    _progT?.cancel();
    _progT = Timer(const Duration(milliseconds: 1500), () {
      final keys = log.keys.toList()..sort();
      final water = {for (final k in keys.length > 30 ? keys.sublist(keys.length - 30) : keys) k: dayLog(k)['water'] ?? 0};
      Api.call('progress_save', {'weights': weights, 'water': water, 'start_kg': A['kg']}).then((_) {}, onError: (_) {});
    });
  }

  /// Swap one meal for another that fits all the person's rules (no repeats from yesterday, today or tomorrow).
  String? swap(int dayIdx, int i) {
    final w = week; final day = w[dayIdx]; final cur = day[i];
    if (cur['missing'] == true) return null;
    final avoid = <String>[];
    for (final d in [w[(dayIdx + 6) % 7], day, w[(dayIdx + 1) % 7]]) {
      for (final x in d) { if (x['missing'] != true) avoid.add('${(x['meal'] as Map)['id']}'); }
    }
    final m = Engine.pick('${cur['slot']}', A, R, avoid);
    final curMeal = (cur['meal'] as Map).cast<String, dynamic>();
    if (m == null || m['id'] == curMeal['id']) return '';
    day[i] = Engine.portion(m, '${cur['slot']}', R['kcal'] as num);
    w[dayIdx] = day; plan!['WEEK'] = w; savePlan();
    return '${m['name']}';
  }

  /// Days in a row with every planned meal ticked (eaten or replaced).
  int streak() {
    final start = parseYmd('${plan!['start']}'); final w = week;
    bool complete(DateTime d) {
      final idx = ((dayDiff(start, d) % 7) + 7) % 7; final l = dayLog(ymd(d)); final done = (l['done'] as Map?) ?? {};
      return w[idx].where((x) => x['missing'] != true).every((x) { final s = mstate(done[x['slot']]); return s == 'done' || s == 'swap'; });
    }
    var d = DateTime.now(); var n = 0;
    if (!complete(d)) d = d.subtract(const Duration(days: 1));
    while (n < 365 && dayDiff(start, d) >= 0 && complete(d)) { n++; d = d.subtract(const Duration(days: 1)); }
    return n;
  }

  /// Share of planned meals followed over the last 7 days.
  J adherence() {
    final start = parseYmd('${plan!['start']}'); final w = week; final out = {'planned': 0, 'done': 0, 'swap': 0, 'skip': 0};
    for (var k = 0; k < 7; k++) {
      final d = DateTime.now().subtract(Duration(days: k)); if (dayDiff(start, d) < 0) break;
      final idx = ((dayDiff(start, d) % 7) + 7) % 7; final done = (dayLog(ymd(d))['done'] as Map?) ?? {};
      for (final x in w[idx]) {
        if (x['missing'] == true) continue;
        final st = mstate(done[x['slot']]);
        if (k == 0 && st.isEmpty) continue;
        out['planned'] = out['planned']! + 1;
        if (st.isNotEmpty) out[st] = out[st]! + 1;
      }
    }
    final p = out['planned']!;
    return {...out, 'pct': p == 0 ? null : ((100 * (out['done']! + out['swap']! * 0.5)) / p).round()};
  }
}
