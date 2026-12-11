import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'engine.dart';
import 'meals.dart';
import 'state.dart';
import 'ui.dart';
import 'web.dart';

class WeekScreen extends StatefulWidget {
  final Widget? bell;
  const WeekScreen({super.key, this.bell});
  @override
  State<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends State<WeekScreen> {
  int? sel;
  bool _pdf = false;
  final _email = TextEditingController();
  bool _showEmail = false; String _msg = ''; bool _msgOk = false;

  Map<String, dynamic> _payload([Map<String, dynamic> extra = const {}]) {
    final s = AppState.I; final R = s.R;
    return {
      'first_name': s.plan!['name'], 'phone': '+91${s.plan!['phone']}', 'diet_identity': R['identity'],
      'plan_targets': s.hideNums ? 'Nutritionist-led plan' : 'Daily target: ${inr(R['kcal'] as num)} kcal · ${R['p']}g protein · ${R['c']}g carbs · ${R['f']}g fat',
      'plan_timeline': !s.hideNums && R['weeks'] != null ? Engine.timelineText(R) : '', 'plan_note': R['note'] ?? '', 'page_url': '$kBase/', 'app_code': s.plan!['code'] ?? '',
      'plan_week': [for (var d = 0; d < 7; d++) {
        'label': 'Day ${d + 1}', 'weekday': weekdays[s.dateFor(d).weekday - 1], 'boost': boostFor(s.week[d]) ?? '',
        'meals': [for (final x in s.week[d]) x['missing'] == true
            ? {'slot': Engine.slotName[x['slot']], 'name': 'Designed by our nutritionist', 'kcal': '', 'p': ''}
            : {'slot': Engine.slotName[x['slot']], 'name': (x['meal'] as Map)['name'], 'kcal': s.hideNums ? '' : x['kcal'], 'p': s.hideNums ? '' : x['p']}],
      }],
      ...extra,
    };
  }

  Future<void> _download() async {
    setState(() => _pdf = true);
    try {
      final r = await Api.lead('pdf', _payload());
      if (r.statusCode != 200) throw ApiError('Couldn’t create the PDF. Try again.');
      final dir = await getTemporaryDirectory(); final f = File('${dir.path}/dietO-7-day-plan.pdf');
      await f.writeAsBytes(r.bodyBytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/pdf')], subject: 'My dietO 7-day plan'));
    } catch (e) { if (mounted) toast(context, '$e'); }
    if (mounted) setState(() => _pdf = false);
  }

  Future<void> _send() async {
    final v = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v)) { setState(() { _msg = 'Please enter a valid email.'; _msgOk = false; }); return; }
    setState(() { _msg = 'Sending…'; _msgOk = true; });
    try {
      final d = await Api.leadJson('', _payload({'email': v, 'send_plan': 'yes'}));
      if (d['emailed'] != true) throw ApiError('');
      final s = AppState.I; (s.plan!['A'] as Map)['email'] = v; s.savePlan();
      setState(() { _msg = 'Sent! Check your inbox (and Promotions).'; _msgOk = true; });
    } catch (_) { setState(() { _msg = 'Couldn’t send right now. Try Download instead.'; _msgOk = false; }); }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I; final ti = s.todayIdx; sel ??= ti;
    final day = s.week[sel!]; final k = day.where((x) => x['missing'] != true).fold<num>(0, (t, x) => t + (x['kcal'] as num)); final p = day.where((x) => x['missing'] != true).fold<num>(0, (t, x) => t + (x['p'] as num));
    final b = boostFor(day);
    if (_email.text.isEmpty) _email.text = '${s.A['email'] ?? ''}';
    return ScreenPage(
      header: TopHeader(title: 'Your 7-day plan', sub: s.hideNums ? 'Nutritionist-led plan' : '${inr(s.R['kcal'] as num)} kcal · ${s.R['p']}g protein a day', chip: '${s.R['identity'] ?? ''}', action: widget.bell),
      children: [
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: 62, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: 7, separatorBuilder: (_, __) => const SizedBox(width: 6), itemBuilder: (_, d) {
            final on = d == sel;
            return GestureDetector(onTap: () => setState(() => sel = d), child: Container(width: 64, decoration: BoxDecoration(color: on ? C.g700 : (d == ti ? C.mint : Colors.white), borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? C.g700 : C.line)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('Day ${d + 1}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: on ? Colors.white : C.ink)),
                Text(d == ti ? 'Today' : weekdays[s.dateFor(d).weekday - 1].substring(0, 3), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: on ? Colors.white70 : C.mute)),
              ])));
          })),
          Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text('${longDate(s.dateFor(sel!))}${s.hideNums ? '' : ' · ${inr(k)} kcal · ${p}g protein'}', style: const TextStyle(fontWeight: FontWeight.w700, color: C.g600, fontSize: 13))),
          for (var i = 0; i < day.length; i++) MealRow(x: day[i], dayIdx: sel!, index: i),
          if (b != null) BoostNote(b),
        ])),
        Row(children: [
          Expanded(child: FilledButton.icon(icon: const Icon(Icons.shopping_basket_rounded), label: const Text('Grocery list'), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GroceryScreen())))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(backgroundColor: Colors.white), icon: const Icon(Icons.menu_book_rounded), label: const Text('Recipes'), onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecipesScreen())))),
        ]),
        const SizedBox(height: 12),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.picture_as_pdf_rounded, 'Your plan as a PDF'),
          Row(children: [
            Expanded(child: FilledButton.icon(icon: _pdf ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.download_rounded), label: const Text('Download'), onPressed: _pdf ? null : _download)),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.mail_rounded), label: const Text('Email it'), onPressed: () => setState(() => _showEmail = !_showEmail))),
          ]),
          if (_showEmail) Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
            Expanded(child: TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'you@email.com'))),
            const SizedBox(width: 8),
            SizedBox(width: 90, child: FilledButton(onPressed: _send, child: const Text('Send'))),
          ])),
          if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg, style: TextStyle(color: _msgOk ? C.g700 : C.red, fontWeight: FontWeight.w600))),
        ])),
        Disclaimer('General nutrition guidance, not medical advice.', onSources: () => openWeb(context, '/legal/sources.html', title: 'Health sources')),
      ],
    );
  }
}

/* ---------- recipes ---------- */
Color _hex(String h) => Color(int.parse('FF${h.replaceAll('#', '')}', radix: 16));

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});
  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  String tag = 'All';
  @override
  Widget build(BuildContext context) {
    final rc = Engine.recipes;
    final tags = <String>['All'];
    for (final r in rc) { for (final t in ['${r['region']}', ...((r['tags'] as List).map((e) => '$e'))]) { if (!tags.contains(t)) tags.add(t); } }
    final list = rc.where((r) => tag == 'All' || r['region'] == tag || (r['tags'] as List).contains(tag)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Healthy recipes', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        const Padding(padding: EdgeInsets.only(bottom: 10), child: Sub('Home-style Mangalorean, Udupi and Karnataka food')),
        SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final t in tags) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(t), selected: t == tag, onSelected: (_) => setState(() => tag = t), selectedColor: C.g700,
              labelStyle: TextStyle(color: t == tag ? Colors.white : C.ink, fontWeight: FontWeight.w700), showCheckmark: false)),
        ])),
        const SizedBox(height: 12),
        GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .78, children: [
          for (final r in list) GestureDetector(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecipeScreen(r: r))),
            child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), clipBehavior: Clip.antiAlias, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: RecipeImage(r: r)),
              Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, height: 1.25)),
                const SizedBox(height: 3),
                Text('${r['kcal']} kcal · ${r['p']} g protein', style: const TextStyle(fontSize: 11.5, color: C.mute, fontWeight: FontWeight.w600)),
              ])),
            ]))),
        ]),
        const Padding(padding: EdgeInsets.only(top: 14), child: Sub('Calories and protein are approximate, per serving.')),
      ]),
    );
  }
}

class RecipeImage extends StatelessWidget {
  final J r;
  const RecipeImage({super.key, required this.r});
  @override
  Widget build(BuildContext context) {
    final col = (r['col'] as List?)?.map((e) => _hex('$e')).toList() ?? [C.g600, C.mint];
    return Container(color: col.length > 1 ? col[1] : C.mint, child: Stack(fit: StackFit.expand, children: [
      Center(child: Icon(Icons.restaurant_rounded, size: 42, color: col[0].withValues(alpha: .7))),
      Image.network('$kBase/img/recipes/${r['id']}.jpg', fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
      if (r['pick'] == true) Positioned(top: 8, left: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: C.g900, borderRadius: BorderRadius.circular(99)),
          child: const Text('Dietician pick', style: TextStyle(color: C.lime, fontSize: 10.5, fontWeight: FontWeight.w800)))),
    ]));
  }
}

class RecipeScreen extends StatelessWidget {
  final J r;
  const RecipeScreen({super.key, required this.r});
  @override
  Widget build(BuildContext context) {
    final ing = (r['ing'] as List).map((e) => '$e').toList(), steps = (r['steps'] as List).map((e) => '$e').toList();
    return Scaffold(
      appBar: AppBar(title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 190, child: RecipeImage(r: r))),
        const SizedBox(height: 12),
        CardBox(child: Row(children: [for (final n in [['${r['kcal']}', 'kcal'], ['${r['p']} g', 'protein'], ['${r['mins']}', 'minutes'], ['${r['serves']}', 'serves']])
          Expanded(child: Column(children: [Text(n[0], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)), Text(n[1], style: const TextStyle(fontSize: 12, color: C.mute, fontWeight: FontWeight.w600))]))])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.shopping_basket_rounded, 'Ingredients'),
          for (final t in ing) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  ', style: TextStyle(color: C.g700, fontWeight: FontWeight.w800)), Expanded(child: Text(t, style: const TextStyle(fontSize: 14.5, height: 1.4)))])),
        ])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.soup_kitchen_rounded, 'Method'),
          for (var i = 0; i < steps.length; i++) Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 24, height: 24, alignment: Alignment.center, margin: const EdgeInsets.only(right: 10), decoration: const BoxDecoration(color: C.g700, shape: BoxShape.circle),
                child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
            Expanded(child: Text(steps[i], style: const TextStyle(fontSize: 14.5, height: 1.45))),
          ])),
        ])),
        if ('${r['tip'] ?? ''}'.isNotEmpty) BoostNote('Dietician tip: ${r['tip']}'),
        const SizedBox(height: 20),
      ]),
    );
  }
}

/* ---------- grocery list ---------- */
class GroceryScreen extends StatefulWidget {
  const GroceryScreen({super.key});
  @override
  State<GroceryScreen> createState() => _GroceryScreenState();
}

class _GroceryScreenState extends State<GroceryScreen> {
  static final cats = <List<dynamic>>[
    ['Vegetables & fruit', RegExp(r'onion|tomato|spinach|palak|carrot|peas|beans|capsicum|cucumber|coriander|mint|methi|drumstick|zucchini|broccoli|cabbage|cauliflower|gourd|lauki|bhindi|okra|brinjal|mushroom|lettuce|avocado|berries|banana|apple|papaya|guava|orange|lemon|ginger|garlic|chilli|curry leaves|sweet potato|potato|beetroot|pumpkin|corn|vegetable|fruit|amla|pomegranate|grapes|kiwi|pear|mango|melon|colocasia|kokum|tamarind|basil|pepper')],
    ['Grains & dals', RegExp(r'rice|oats|poha|ragi|jowar|bajra|millet|quinoa|dalia|wheat|atta|bread|roti|chapati|rava|semolina|suji|besan|dal|moong|toor|urad|masoor|chana|rajma|lentil|chickpea|muesli|noodle|pasta|flour|sprout|idli|dosa|bran|sourdough')],
    ['Dairy & eggs', RegExp(r'milk|curd|yogurt|paneer|cheese|butter|ghee|chaas|buttermilk|cream|egg')],
    ['Meat & fish', RegExp(r'chicken|fish|mutton|prawn|keema|mince|salmon|tuna|meat|mackerel')],
    ['Nuts, seeds & others', RegExp(r'.*')],
  ];
  Map<String, bool> got = {}; late String key;
  @override
  void initState() {
    super.initState();
    key = 'dieto_grocery_${AppState.I.plan!['savedAt'] ?? AppState.I.plan!['start']}';
    SharedPreferences.getInstance().then((sp) { final l = sp.getStringList(key) ?? []; if (mounted) setState(() => got = {for (final x in l) x: true}); });
  }
  void _toggle(String n, bool v) async {
    setState(() => got[n] = v);
    (await SharedPreferences.getInstance()).setStringList(key, got.entries.where((e) => e.value).map((e) => e.key).toList());
  }
  @override
  Widget build(BuildContext context) {
    final count = <String, int>{};
    for (final day in AppState.I.week) { for (final x in day) { if (x['missing'] == true) continue; for (var t in '${(x['meal'] as Map)['ing'] ?? ''}'.split(',')) { t = t.trim().toLowerCase(); if (t.isNotEmpty) count[t] = (count[t] ?? 0) + 1; } } }
    final groups = [for (final c in cats) MapEntry(c[0] as String, <String>[])];
    for (final t in (count.keys.toList()..sort())) { for (var i = 0; i < cats.length; i++) { if ((cats[i][1] as RegExp).hasMatch(t)) { groups[i].value.add(t); break; } } }
    final g2 = groups.where((g) => g.value.isNotEmpty).toList();
    final text = 'My dietO grocery list:\n${g2.map((g) => '\n${g.key}:\n${g.value.where((i) => got[i] != true).map((i) => '• $i').join('\n')}').join('\n')}';
    return Scaffold(
      appBar: AppBar(title: const Text('Grocery list', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        CardBox(padding: const EdgeInsets.fromLTRB(8, 10, 8, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final g in g2) ...[
            Padding(padding: const EdgeInsets.fromLTRB(8, 10, 8, 2), child: Text(g.key.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.g600, letterSpacing: .6))),
            for (final it in g.value) CheckboxListTile(dense: true, value: got[it] == true, onChanged: (v) => _toggle(it, v == true), activeColor: C.g700, controlAffinity: ListTileControlAffinity.leading,
                title: Text(it[0].toUpperCase() + it.substring(1), style: TextStyle(decoration: got[it] == true ? TextDecoration.lineThrough : null, color: got[it] == true ? C.mute : C.ink, fontWeight: FontWeight.w600)),
                secondary: Text(count[it]! > 1 ? '${count[it]} meals' : '1 meal', style: const TextStyle(fontSize: 12, color: C.mute))),
          ],
        ])),
        FilledButton.icon(icon: const Icon(Icons.share_rounded), label: const Text('Share on WhatsApp'),
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication)),
        const Padding(padding: EdgeInsets.only(top: 12), child: Sub('Quantities depend on your portions and family size. Items you tick stay ticked on this phone.')),
      ]),
    );
  }
}
