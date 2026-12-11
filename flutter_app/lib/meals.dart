// Meal rows, the meal-details sheet and the eaten / skipped / replaced choices, shared by Today and the 7-day plan.
import 'package:flutter/material.dart';
import 'engine.dart';
import 'plan.dart';
import 'state.dart';
import 'ui.dart';

IconData dishIcon(J m) {
  final n = '${m['name']} ${m['ing']}'.toLowerCase();
  final map = <List<dynamic>>[
    [RegExp(r'omelette|bhurji|boiled egg|egg curry|fried millet|\begg\b'), Icons.egg_alt_rounded], [RegExp(r'fish|bangude'), Icons.set_meal_rounded],
    [RegExp(r'chicken|keema|kori'), Icons.kebab_dining_rounded], [RegExp(r'salad|bowl|kosambari'), Icons.eco_rounded],
    [RegExp(r'dosa|chilla|cheela|uttapam|paratha|idli|toast|roti'), Icons.bakery_dining_rounded], [RegExp(r'soup|sambar|kadhi|khichdi|dal|curry|bisi bele|chana masala|saaru'), Icons.soup_kitchen_rounded],
    [RegExp(r'yogurt|chaas|curd|kadhi'), Icons.local_drink_rounded], [RegExp(r'makhana|peanut|almond|nuts'), Icons.grain_rounded],
    [RegExp(r'fruit'), Icons.spa_rounded], [RegExp(r'upma|poha|oats|mudde'), Icons.rice_bowl_rounded],
  ];
  for (final e in map) { if ((e[0] as RegExp).hasMatch(n)) return e[1] as IconData; }
  return Icons.restaurant_rounded;
}

class MealRow extends StatelessWidget {
  final J x; final int dayIdx; final int index; final String? date;   // date set = today's checkable list
  const MealRow({super.key, required this.x, required this.dayIdx, required this.index, this.date});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final slot = Engine.slotName[x['slot']] ?? '';
    if (x['missing'] == true) {
      return _row(context, Icons.restaurant_menu_rounded, slot, 'Designed by our nutritionist', '', '', null);
    }
    final m = (x['meal'] as Map).cast<String, dynamic>();
    final st = date == null ? '' : mstate(((s.dayLog(date!)['done'] as Map?) ?? {})[x['slot']]);
    final meta = s.hideNums ? 'Balanced portion' : '${x['kcal']} kcal · ${x['p']}g protein';
    return _row(context, dishIcon(m), slot + (st == 'skip' ? ' · skipped' : st == 'swap' ? ' · ate something else' : ''), '${m['name']}', meta, st, m);
  }

  Widget _row(BuildContext context, IconData icon, String slot, String name, String meta, String st, J? m) {
    final done = st == 'done';
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: m == null ? null : () => mealSheet(context, x, date),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Container(width: 50, height: 50, decoration: BoxDecoration(color: done ? C.g700 : C.mint, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: done ? Colors.white : C.g700, size: 24)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(slot.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: C.g600, letterSpacing: .6)),
            const SizedBox(height: 2),
            Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.25, decoration: st == 'skip' ? TextDecoration.lineThrough : null, color: st == 'skip' ? C.mute : C.ink)),
            if (meta.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(meta, style: const TextStyle(fontSize: 12.5, color: C.mute, fontWeight: FontWeight.w600))),
          ])),
          if (m != null) IconButton(tooltip: 'Swap', icon: const Icon(Icons.autorenew_rounded, color: C.mute, size: 22), onPressed: () {
            final r = AppState.I.swap(dayIdx, index);
            toast(context, r == null ? 'Can’t swap this meal' : r.isEmpty ? 'No other option fits all your rules for this meal yet.' : 'Swapped for $r');
          }),
          if (date != null && m != null)
            IconButton(
              tooltip: st.isEmpty ? 'Mark this meal' : 'Change',
              icon: Icon(st == 'skip' ? Icons.cancel_rounded : st == 'swap' ? Icons.repeat_rounded : done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  color: st.isEmpty ? C.line : st == 'skip' ? C.mute : C.g700, size: 30),
              onPressed: () { if (st.isEmpty) { AppState.I.setMeal(date!, '${x['slot']}', 'done'); } else { statusSheet(context, x, date!); } },
            ),
        ]),
      ),
    );
  }
}

void statusSheet(BuildContext context, J x, String date) {
  final cur = mstate(((AppState.I.dayLog(date)['done'] as Map?) ?? {})[x['slot']]);
  final m = (x['meal'] as Map).cast<String, dynamic>();
  sheet(context, (c) => [
        Text((Engine.slotName[x['slot']] ?? '').toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.g600, letterSpacing: .6)),
        Padding(padding: const EdgeInsets.only(top: 4, bottom: 12), child: Text('${m['name']}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        for (final o in [['done', Icons.check_circle_rounded, 'I ate it'], ['swap', Icons.repeat_rounded, 'I ate something else'], ['skip', Icons.cancel_rounded, 'I skipped it']])
          Padding(padding: const EdgeInsets.only(bottom: 8), child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(backgroundColor: cur == o[0] ? C.mint : null, alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 16)),
            icon: Icon(o[1] as IconData), label: Text(o[2] as String),
            onPressed: () { Navigator.pop(c); AppState.I.setMeal(date, '${x['slot']}', o[0] as String); })),
        if (cur.isNotEmpty) TextButton(onPressed: () { Navigator.pop(c); AppState.I.setMeal(date, '${x['slot']}', ''); }, child: const Text('Clear')),
      ]);
}

void mealSheet(BuildContext context, J x, String? date) {
  final s = AppState.I; final m = (x['meal'] as Map).cast<String, dynamic>(); final how = Engine.how['${m['id']}'] ?? [];
  final name = '${m['name']}'.toLowerCase();
  final rec = Engine.recipes.where((r) => '${r['name']}'.toLowerCase().split(' ').where((w) => w.length > 4 && name.contains(w)).length >= 2).firstOrNull;
  sheet(context, (c) => [
        Text((Engine.slotName[x['slot']] ?? '').toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: C.g600, letterSpacing: .6)),
        Padding(padding: const EdgeInsets.only(top: 4, bottom: 14), child: Text('${m['name']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.25))),
        if (!s.hideNums) Row(children: [for (final n in [['${x['kcal']}', 'kcal'], ['${x['p']} g', 'protein'], ['${x['c']} g', 'carbs'], ['${x['f']} g', 'fat']])
          Expanded(child: Container(margin: const EdgeInsets.only(right: 6), padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: C.mint, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [Text(n[0], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text(n[1], style: const TextStyle(fontSize: 11.5, color: C.mute, fontWeight: FontWeight.w600))])))]),
        if ('${m['ing'] ?? ''}'.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('Ingredients', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          Wrap(spacing: 6, runSpacing: 6, children: '${m['ing']}'.split(',').map((t) => Chip(label: Text(t.trim()), visualDensity: VisualDensity.compact, side: const BorderSide(color: C.line), backgroundColor: Colors.white)).toList()),
        ],
        if (how.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('How to make it', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          for (var i = 0; i < how.length; i++) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 22, height: 22, alignment: Alignment.center, margin: const EdgeInsets.only(right: 10, top: 1), decoration: const BoxDecoration(color: C.g700, shape: BoxShape.circle),
                child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
            Expanded(child: Text(how[i], style: const TextStyle(fontSize: 14.5, height: 1.45))),
          ])),
        ],
        if (rec != null) Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(icon: const Icon(Icons.menu_book_rounded), label: const Text('Full recipe'),
            onPressed: () { Navigator.pop(c); Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecipeScreen(r: rec))); })),
        Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Sub(s.hideNums ? 'Portions are tuned for you by our nutritionist.' : 'Portion sized for your ${inr(s.R['kcal'] as num)} kcal day.')),
        if (date != null) Row(children: [
          Expanded(child: FilledButton.icon(icon: const Icon(Icons.check_circle_rounded), label: const Text('I ate it'), onPressed: () { Navigator.pop(c); s.setMeal(date, '${x['slot']}', 'done'); })),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton(child: const Text('Other options'), onPressed: () { Navigator.pop(c); statusSheet(context, x, date); })),
        ]) else OutlinedButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
      ]);
}

/// "Add about 20g protein: …" when the day's meals fall short of the protein target.
String? boostFor(List<J> day) {
  final s = AppState.I; if (s.hideNums) return null;
  final have = day.where((x) => x['missing'] != true).fold<num>(0, (t, x) => t + (x['p'] as num));
  final gap = (s.R['p'] as num) - have; if (gap < 8) return null;
  final g = (gap / 5).ceil() * 5; final a = s.A; final allergies = (a['allergies'] as List?) ?? [];
  final opts = a['pref'] == 'vegan' || allergies.contains('dairy') ? 'roasted chana, sprouts, tofu or a plant-protein shake'
      : a['pref'] == 'nonveg' || a['pref'] == 'egg' ? '2–3 boiled eggs, Greek yogurt, paneer or a scoop of whey' : 'Greek yogurt, paneer, sprouts or a scoop of whey';
  return 'Add about ${g}g protein: $opts.';
}

class BoostNote extends StatelessWidget {
  final String text;
  const BoostNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFFF6DF), borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.fitness_center_rounded, size: 18, color: Color(0xFF8A6200)), const SizedBox(width: 8), Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, color: Color(0xFF6E4E00), height: 1.4)))]),
      );
}
