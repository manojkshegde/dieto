import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'engine.dart';
import 'push.dart';
import 'signin.dart';
import 'state.dart';
import 'ui.dart';
import 'web.dart';

class MeScreen extends StatelessWidget {
  final Widget? bell;
  const MeScreen({super.key, this.bell});
  @override
  Widget build(BuildContext context) {
    final s = AppState.I; final A = s.A; final R = s.R;
    final kv = <List<String>>[
      ['Plan', '${R['identity'] ?? ''}'],
      ['Daily target', s.hideNums ? 'Set by your nutritionist' : '${inr(R['kcal'] as num)} kcal · ${R['p']}g protein'],
      ['Diet', Engine.prefName[A['pref']] ?? ''],
      ['Meals', ((A['slots'] as List?) ?? []).map((x) => Engine.slotName[x] ?? '').join(', ')],
      ['Started', () { final d = parseYmd('${s.plan!['start']}'); return '${d.day} ${months[d.month - 1]} ${d.year}'; }()],
    ];
    Widget link(IconData i, String t, VoidCallback f, {Color? col}) => ListTile(leading: Icon(i, color: col ?? C.g700), title: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: col ?? C.ink)), trailing: const Icon(Icons.chevron_right_rounded, color: C.mute), onTap: f, contentPadding: EdgeInsets.zero, dense: true);
    return ScreenPage(
      header: TopHeader(title: '${s.plan!['name'] ?? 'You'}', sub: '+91 ${s.plan!['phone'] ?? s.user?['phone'] ?? ''}', action: bell),
      children: [
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.person_rounded, 'Your plan'),
          for (final r in kv) if (r[1].isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(r[0], style: const TextStyle(color: C.mute))), Expanded(child: Text(r[1], style: const TextStyle(fontWeight: FontWeight.w700))),
          ])),
          const SizedBox(height: 10),
          OutlinedButton.icon(icon: const Icon(Icons.edit_rounded), label: const Text('Edit my details'), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditScreen()))),
        ])),
        if ('${s.plan!['code'] ?? ''}'.isNotEmpty) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.smartphone_rounded, 'Your app code'),
          const Sub('Use it to open your plan on another phone.'),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text('${s.plan!['code']}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 3, fontFamily: 'monospace'))),
            OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(80, 40)), onPressed: () { Clipboard.setData(ClipboardData(text: '${s.plan!['code']}')); toast(context, 'Code copied'); }, child: const Text('Copy')),
          ]),
        ])),
        CardBox(child: s.signedIn
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const CardTitle(Icons.verified_user_rounded, 'Signed in'),
                Sub('+91 ${s.user?['phone'] ?? ''} · your plan and dietician chats are saved to this number.'),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: () async {
                  final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Sign out?'), content: const Text('Your plan stays saved to your number. Sign in again any time.'),
                      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out'))]));
                  if (ok == true) await s.signOut(Push.token);
                }, child: const Text('Sign out')),
              ])
            : SignInBox(phone: '${s.plan!['phone'] ?? ''}', name: '${s.plan!['name'] ?? ''}', title: 'Save your plan to your number', sub: 'Sign in to open your plan and dietician chats on any phone.',
                onDone: (_) { s.savePlan(); toast(context, 'Signed in'); })),
        CardBox(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Column(children: [
          link(Icons.chat_bubble_rounded, 'Chat with a dietician', () => openWeb(context, '/consult/', title: 'Dietician chat')),
          link(Icons.auto_awesome_rounded, 'Ask dietO AI', () => openWeb(context, '/?chat=1&from=app', title: 'dietO AI')),
          link(Icons.menu_book_rounded, 'Healthy recipes', () => Navigator.of(context).pushNamed('/recipes')),
          if (s.signedIn) ...[
            link(Icons.receipt_long_rounded, 'Account, invoices and privacy', () => openWeb(context, '/consult/#account', title: 'Account')),
            link(Icons.card_giftcard_rounded, 'Invite friends, get free minutes', () => openWeb(context, '/consult/#refer', title: 'Invite friends')),
            link(Icons.translate_rounded, 'Chat language', () => openWeb(context, '/consult/#lang', title: 'Chat language')),
          ],
          link(Icons.health_and_safety_rounded, 'Health information sources', () => openWeb(context, '/legal/sources.html', title: 'Health sources')),
          link(Icons.policy_rounded, 'Privacy, terms and refunds', () => openWeb(context, '/legal/privacy.html', title: 'Privacy')),
          link(Icons.refresh_rounded, 'Retake the diet test', () => openWeb(context, '/?start=1&from=app', title: 'Diet test')),
          link(Icons.medical_services_rounded, 'Dietician sign-in', () => openWeb(context, '/dietician/', title: 'Dietician')),
        ])),
        if (s.signedIn) const NotifCard(),
        const WaitlistCard(),
        const SizedBox(height: 20),
      ],
    );
  }
}

class NotifCard extends StatefulWidget {
  const NotifCard({super.key});
  @override
  State<NotifCard> createState() => _NotifCardState();
}

class _NotifCardState extends State<NotifCard> {
  Map<String, dynamic>? p; String err = '';
  static const cats = [['chat', 'Dietician chat updates', 'When your dietician joins or replies'], ['plan', 'Diet plan updates', 'When your plan is ready or updated'],
    ['meal', 'Meal reminders', 'Breakfast, lunch and dinner, with that meal'], ['water', 'Water reminders', 'A few times a day'], ['progress', 'Progress reminders', 'A weekly weigh-in nudge on Sunday morning']];
  @override
  void initState() { super.initState(); Api.call('notif_prefs').then((r) { if (mounted) setState(() => p = (r['prefs'] as Map).cast<String, dynamic>()); }, onError: (e) { if (mounted) setState(() => err = '$e'); }); }
  Future<void> _set(Map<String, dynamic> set) async {
    try { final r = await Api.call('notif_prefs', {'set': set}); setState(() => p = (r['prefs'] as Map).cast<String, dynamic>()); } catch (e) { if (mounted) toast(context, '$e'); }
  }
  String _hm(num v) => '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toInt().toString().padLeft(2, '0')}';
  Future<int?> _pick(num v) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: v ~/ 60, minute: (v % 60).toInt()));
    return t == null ? null : t.hour * 60 + t.minute;
  }
  @override
  Widget build(BuildContext context) {
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const CardTitle(Icons.notifications_rounded, 'Notifications'),
      if (p == null) Sub(err.isEmpty ? 'Loading…' : err),
      if (p != null) for (final c in cats) ...[
        SwitchListTile(contentPadding: EdgeInsets.zero, value: p![c[0]] == true, activeThumbColor: C.g700, title: Text(c[1], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)), subtitle: Text(c[2]),
            onChanged: (v) { setState(() => p![c[0]] = v); _set({c[0]: v}); if (v) Push.registerUser(); }),
        if (c[0] == 'meal' && p!['meal'] == true && p!['meal_times'] is Map) Wrap(spacing: 8, children: [
          for (final m in [['b', 'Breakfast'], ['l', 'Lunch'], ['d', 'Dinner']]) ActionChip(label: Text('${m[1]} ${_hm((p!['meal_times'] as Map)[m[0]] as num)}'), onPressed: () async {
            final v = await _pick((p!['meal_times'] as Map)[m[0]] as num); if (v == null) return;
            final mt = Map<String, dynamic>.from(p!['meal_times'] as Map)..[m[0]] = v; _set({'meal_times': mt});
          }),
        ]),
        if (c[0] == 'water' && p!['water'] == true && p!['water_times'] is List) Wrap(spacing: 8, children: [
          for (var i = 0; i < (p!['water_times'] as List).length; i++) InputChip(label: Text(_hm((p!['water_times'] as List)[i] as num)), onPressed: () async {
            final v = await _pick((p!['water_times'] as List)[i] as num); if (v == null) return;
            final w = List<dynamic>.from(p!['water_times'] as List)..[i] = v; _set({'water_times': w});
          }, onDeleted: (p!['water_times'] as List).length < 2 ? null : () { final w = List<dynamic>.from(p!['water_times'] as List)..removeAt(i); _set({'water_times': w}); }),
          if ((p!['water_times'] as List).length < 8) ActionChip(label: const Text('+ Add time'), onPressed: () { final w = List<dynamic>.from(p!['water_times'] as List); final last = w.isEmpty ? 600 : (w.last as num); w.add((last + 120).clamp(0, 1435)); _set({'water_times': w}); }),
        ]),
      ],
    ]));
  }
}

class WaitlistCard extends StatefulWidget {
  const WaitlistCard({super.key});
  @override
  State<WaitlistCard> createState() => _WaitlistCardState();
}

class _WaitlistCardState extends State<WaitlistCard> {
  String joined = ''; final c = TextEditingController(); String err = ''; bool busy = false;
  @override
  void initState() { super.initState(); SharedPreferences.getInstance().then((sp) { if (mounted) setState(() => joined = sp.getString('dieto_waitlist') ?? ''); }); }
  @override
  Widget build(BuildContext context) {
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const CardTitle(Icons.delivery_dining_rounded, 'Your plan, cooked and delivered'),
      const Sub('Fresh lunch and dinner made to your plan, coming soon to Mangalore. Join the waitlist for launch prices.'),
      const SizedBox(height: 10),
      if (joined.isNotEmpty) Text('You’re on the list for $joined. We’ll message you on WhatsApp.', style: const TextStyle(color: C.g700, fontWeight: FontWeight.w700))
      else Row(children: [
        Expanded(child: TextField(controller: c, decoration: const InputDecoration(hintText: 'Your area, e.g. Kadri'))),
        const SizedBox(width: 8),
        SizedBox(width: 90, child: FilledButton(onPressed: busy ? null : () async {
          final a = c.text.trim(); if (a.length < 2) { setState(() => err = 'Please add your area.'); return; }
          setState(() => busy = true);
          try {
            final r = await Api.call('waitlist_join', {'area': a, 'phone': AppState.I.plan?['phone']});
            (await SharedPreferences.getInstance()).setString('dieto_waitlist', a);
            setState(() => joined = a); if (mounted) toast(context, 'You’re on the list · ${r['count']} waiting');
          } catch (e) { setState(() => err = '$e'); }
          if (mounted) setState(() => busy = false);
        }, child: const Text('Join'))),
      ]),
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err, style: const TextStyle(color: C.red, fontWeight: FontWeight.w600))),
    ]));
  }
}

/* ---------- edit my details: the plan is rebuilt to match ---------- */
class EditScreen extends StatefulWidget {
  const EditScreen({super.key});
  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  late Map<String, dynamic> a;
  final t = <String, TextEditingController>{};
  String err = '';
  static const planKeys = ['age', 'gender', 'cm', 'kg', 'targetKg', 'goal', 'pref', 'slots', 'activity', 'conditions', 'allergies', 'pregnant'];

  @override
  void initState() {
    super.initState();
    a = Map<String, dynamic>.from(AppState.I.A);
    for (final k in ['slots', 'conditions', 'allergies']) { a[k] = List<String>.from(((a[k] as List?) ?? []).map((e) => '$e')); }
    String v(String k) => a[k] == null ? '' : '${a[k]}';
    t['name'] = TextEditingController(text: '${AppState.I.plan!['name'] ?? a['name'] ?? ''}');
    for (final k in ['email', 'age', 'cm', 'kg', 'targetKg', 'condOther', 'allergyOther']) { t[k] = TextEditingController(text: v(k)); }
  }

  Widget _field(String label, String k, {TextInputType? kb, String? hint, String? help}) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: C.ink2)), const SizedBox(height: 5),
        TextField(controller: t[k], keyboardType: kb, decoration: InputDecoration(hintText: hint)),
        if (help != null) Padding(padding: const EdgeInsets.only(top: 4), child: Sub(help)),
      ]));

  Widget _pick(String label, String k, List<List<String>> opts, {bool multi = false}) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: C.ink2)), const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final o in opts) () {
          final on = multi ? (a[k] as List).contains(o[0]) : a[k] == o[0];
          return ChoiceChip(label: Text(o[1]), selected: on, showCheckmark: false, selectedColor: C.g700, labelStyle: TextStyle(color: on ? Colors.white : C.ink, fontWeight: FontWeight.w700),
              onSelected: (_) => setState(() { if (multi) { final l = a[k] as List; if (on) { l.remove(o[0]); } else { l.add(o[0]); } } else { a[k] = o[0]; } }));
        }()]),
      ]));

  void _save() {
    double? n(String k) => double.tryParse(t[k]!.text.replaceAll(',', '.'));
    final na = Map<String, dynamic>.from(a)..addAll({
      'name': t['name']!.text.trim(), 'email': t['email']!.text.trim().toLowerCase(), 'age': n('age'), 'cm': n('cm'), 'kg': n('kg'), 'targetKg': n('targetKg'),
      'condOther': t['condOther']!.text.trim(), 'allergyOther': t['allergyOther']!.text.trim(), 'pregnant': a['gender'] == 'male' ? 'no' : (a['pregnant'] ?? 'no'),
    });
    final age = na['age'] as double?, cm = na['cm'] as double?, kg = na['kg'] as double?, tk = na['targetKg'] as double?;
    final e = (na['name'] as String).isEmpty ? 'Please enter your name.'
        : (na['email'] as String).isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(na['email']) ? 'Please check your email.'
        : age == null || age < 14 || age > 90 ? 'Age should be between 14 and 90.'
        : cm == null || cm < 120 || cm > 220 ? 'Height should be between 120 and 220 cm.'
        : kg == null || kg < 30 || kg > 250 ? 'Weight should be between 30 and 250 kg.'
        : tk != null && (tk < 30 || tk > 250) ? 'Target weight should be between 30 and 250 kg, or empty.'
        : (na['slots'] as List).isEmpty ? 'Pick at least one meal.' : '';
    if (e.isNotEmpty) { setState(() => err = e); return; }
    for (final k in ['age', 'cm']) { na[k] = (na[k] as double).round(); }
    for (final k in ['slots', 'conditions', 'allergies']) { (na[k] as List).sort(); }
    na['conditions_none'] = (na['conditions'] as List).isEmpty && (na['condOther'] as String).isEmpty;
    na['allergies_none'] = (na['allergies'] as List).isEmpty && (na['allergyOther'] as String).isEmpty;
    final old = AppState.I.A;
    String norm(dynamic v) => v is List ? (v.map((e) => '$e').toList()..sort()).join(',') : (v == null ? '' : (v is num && v == v.roundToDouble() ? '${v.round()}' : '$v'));
    final changed = planKeys.any((k) => norm(old[k]) != norm(na[k]));
    Future<void> commit() async {
      final s = AppState.I;
      s.plan!['A'] = na; s.plan!['name'] = na['name'];
      if (changed) { final r = Engine.rebuild(na); s.plan!['R'] = r; s.plan!['WEEK'] = Engine.buildWeek(na, r); }
      s.savePlan();
      final R = s.R;
      s.ping({'name': na['name'], 'email': na['email'], 'age': na['age'], 'height_cm': na['cm'], 'weight_kg': na['kg'], 'target_kg': na['targetKg'] ?? '', 'diet_identity': R['identity'], 'calories': s.hideNums ? '' : R['kcal']});
      if (s.signedIn) Api.call('me_update', {'name': na['name'], 'email': na['email']}).then((_) {}, onError: (_) {});
      if (mounted) { toast(context, changed ? 'Saved. Your plan is updated.' : 'Saved'); Navigator.pop(context); }
    }
    if (!changed) { commit(); return; }
    showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Update your 7-day plan?'), content: const Text('Your plan will be rebuilt to match these changes. Meal swaps you made this week will be replaced.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Update plan'))])).then((ok) { if (ok == true) commit(); });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit my details', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Sub('Change anything you told us. Your plan updates to match.')),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.person_rounded, 'About you'),
          _field('Name', 'name'),
          _field('Email', 'email', kb: TextInputType.emailAddress, hint: 'Optional', help: 'Leave it empty to remove your email.'),
          Row(children: [Expanded(child: _field('Age', 'age', kb: TextInputType.number)), const SizedBox(width: 10), Expanded(child: _field('Height (cm)', 'cm', kb: TextInputType.number))]),
          Row(children: [Expanded(child: _field('Starting weight (kg)', 'kg', kb: const TextInputType.numberWithOptions(decimal: true))), const SizedBox(width: 10),
            Expanded(child: _field('Target weight (kg)', 'targetKg', kb: const TextInputType.numberWithOptions(decimal: true), hint: 'Optional'))]),
          _pick('Gender', 'gender', [['female', 'Female'], ['male', 'Male'], ['other', 'Other']]),
        ])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.flag_rounded, 'Goal & food'),
          _pick('Main goal', 'goal', [['lose', 'Lose weight'], ['gain', 'Gain muscle'], ['maintain', 'Maintain & eat clean'], ['medical', 'Manage a condition'], ['wellness', 'General wellness']]),
          _pick('Diet', 'pref', [['veg', 'Vegetarian'], ['nonveg', 'Non-veg'], ['egg', 'Eggetarian'], ['vegan', 'Vegan'], ['jain', 'Jain']]),
          _pick('Meals in your plan', 'slots', [['b', 'Breakfast'], ['l', 'Lunch'], ['s', 'Evening snack'], ['d', 'Dinner']], multi: true),
          _pick('How active you are', 'activity', [['sit', 'Mostly sitting'], ['some', 'On my feet sometimes'], ['active', 'Active / daily workouts'], ['athlete', 'Very active']]),
        ])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.monitor_heart_rounded, 'Health'),
          _pick('Conditions', 'conditions', [['diabetes', 'Diabetes'], ['pcos', 'PCOS / PCOD'], ['thyroid', 'Thyroid'], ['bp', 'High BP'], ['cholesterol', 'Cholesterol'], ['liver', 'Fatty liver'], ['heart', 'Heart condition']], multi: true),
          _field('Other condition', 'condOther', hint: 'Optional'),
          _pick('Food allergies', 'allergies', [['nuts', 'Nuts'], ['dairy', 'Dairy'], ['gluten', 'Gluten'], ['shellfish', 'Shellfish'], ['soy', 'Soy'], ['egg', 'Eggs']], multi: true),
          _field('Other allergy', 'allergyOther', hint: 'Optional'),
          if (a['gender'] != 'male') _pick('Pregnant or breastfeeding?', 'pregnant', [['no', 'No'], ['yes', 'Yes']]),
        ])),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(err, style: const TextStyle(color: C.red, fontWeight: FontWeight.w700))),
        FilledButton.icon(icon: const Icon(Icons.check_rounded), label: const Text('Save changes'), onPressed: _save),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        const SizedBox(height: 30),
      ]),
    );
  }
}

/* ---------- notifications inbox ---------- */
class InboxScreen extends StatefulWidget {
  final void Function(String url) open;
  const InboxScreen({super.key, required this.open});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<J>? items; String err = '';
  @override
  void initState() {
    super.initState();
    Api.call('inbox', {'read_all': true}).then((r) { AppState.I.unread = 0; if (mounted) setState(() => items = ((r['items'] as List?) ?? []).map((e) => (e as Map).cast<String, dynamic>()).toList()); },
        onError: (e) { if (mounted) setState(() => err = '$e'); });
  }
  static const icons = {'chat': Icons.chat_bubble_rounded, 'plan': Icons.assignment_rounded, 'meal': Icons.restaurant_rounded, 'water': Icons.water_drop_rounded, 'progress': Icons.monitor_weight_rounded, 'account': Icons.account_balance_wallet_rounded};
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications', style: TextStyle(fontWeight: FontWeight.w800))),
      body: items == null
          ? Center(child: err.isEmpty ? const CircularProgressIndicator() : Padding(padding: const EdgeInsets.all(24), child: Sub(err)))
          : items!.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(30), child: Sub('Nothing yet. Chat updates, plan alerts and reminders will show here.', align: TextAlign.center)))
              : ListView.separated(padding: const EdgeInsets.all(14), itemCount: items!.length, separatorBuilder: (_, __) => const SizedBox(height: 8), itemBuilder: (_, i) {
                  final n = items![i]; final at = DateTime.fromMillisecondsSinceEpoch(((n['at'] as num?) ?? 0).toInt() * 1000);
                  return CardBox(padding: const EdgeInsets.all(14), onTap: () { final u = '${n['url'] ?? ''}'; if (u.isNotEmpty) { Navigator.pop(context); widget.open(u); } },
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(width: 40, height: 40, decoration: BoxDecoration(color: n['read'] == true ? C.mint : C.lime, shape: BoxShape.circle), child: Icon(icons[n['cat']] ?? Icons.notifications_rounded, color: C.g700, size: 20)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        if ('${n['body'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text('${n['body']}', style: const TextStyle(color: C.ink2, height: 1.35))),
                        Padding(padding: const EdgeInsets.only(top: 4), child: Text('${shortDate(at)}, ${at.hour % 12 == 0 ? 12 : at.hour % 12}:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}', style: const TextStyle(color: C.mute, fontSize: 12))),
                      ])),
                    ]));
                }),
    );
  }
}
