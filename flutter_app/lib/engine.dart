// The dietO plan engine: the same maths and meal picking as the website's diet test (site-index.html, DIETO),
// so a plan made on the website and a plan rebuilt in the app match.
import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart' show rootBundle;

typedef J = Map<String, dynamic>;

class Engine {
  static List<J> menu = [];
  static Map<String, List<String>> how = {};
  static List<J> recipes = [];

  static Future<void> load() async {
    final m = jsonDecode(await rootBundle.loadString('assets/menu.json')) as J;
    menu = (m['menu'] as List).cast<J>();
    how = (m['how'] as J).map((k, v) => MapEntry(k, (v as List).cast<String>()));
    recipes = (jsonDecode(await rootBundle.loadString('assets/recipes.json')) as List).cast<J>();
  }

  static const slotName = {'b': 'Breakfast', 'l': 'Lunch', 's': 'Evening snack', 'd': 'Dinner'};
  static const slotShare = {'b': .25, 'l': .35, 's': .10, 'd': .30};
  static const prefTypes = {
    'veg': ['vegan', 'veg'], 'nonveg': ['vegan', 'veg', 'egg', 'nonveg'], 'egg': ['vegan', 'veg', 'egg'], 'vegan': ['vegan'], 'jain': ['vegan', 'veg'],
  };
  static const condTag = {'diabetes': 'lowgi', 'pcos': 'lowgi', 'bp': 'heart', 'cholesterol': 'heart', 'liver': 'heart', 'heart': 'heart', 'thyroid': 'highprotein'};
  static const condName = {'diabetes': 'Diabetic-Friendly', 'pcos': 'PCOS-Friendly', 'thyroid': 'Thyroid-Supportive', 'bp': 'Heart-Healthy · Low Sodium', 'cholesterol': 'Heart-Healthy', 'liver': 'Liver-Friendly', 'heart': 'Heart-Healthy'};
  static const condTxt = {'diabetes': 'diabetes', 'pcos': 'PCOS', 'thyroid': 'thyroid', 'bp': 'blood pressure', 'cholesterol': 'cholesterol', 'liver': 'fatty liver', 'heart': 'heart condition'};
  static const goalName = {'lose': 'Fat Loss', 'gain': 'Muscle Gain', 'maintain': 'Clean Eating', 'medical': 'Balanced Therapeutic', 'wellness': 'Balanced Wellness'};
  static const prefName = {'veg': 'Vegetarian', 'nonveg': 'Non-Vegetarian', 'egg': 'Eggetarian', 'vegan': 'Vegan', 'jain': 'Jain'};
  static const cuisineName = {'north': 'North Indian', 'south': 'South Indian', 'cont': 'Continental', 'asian': 'Asian'};

  static final _rnd = Random();
  static List<String> _list(dynamic v) => v is List ? v.map((e) => '$e').toList() : <String>[];
  static double _num(dynamic v, [double d = 0]) => v is num ? v.toDouble() : double.tryParse('$v') ?? d;

  /* ---------- nutrition maths ---------- */
  static J calc(J a) {
    final gender = '${a['gender']}';
    final kg = _num(a['kg'], 70), cm = _num(a['cm'], 165), age = _num(a['age'], 30);
    final conditions = _list(a['conditions']);
    final sexK = gender == 'male' ? 5 : gender == 'female' ? -161 : -78;
    final bmr = 10 * kg + 6.25 * cm - 5 * age + sexK;
    final actBase = {'sit': 1.2, 'some': 1.375, 'active': 1.55, 'athlete': 1.725}[a['activity']] ?? 1.3;
    final actAdd = {'none': 0.0, 'w12': .05, 'w35': .1, 'daily': .15}[a['workouts']] ?? 0.0;
    final bodyAdj = {'lean': .02, 'average': 0.0, 'heavy': -.02}[a['bodytype']] ?? 0.0;
    final mult = min(1.9, actBase + actAdd + bodyAdj);
    final tdee = bmr * mult;
    final m2 = pow(cm / 100, 2).toDouble(), bmi = kg / m2;
    final cautious = conditions.isNotEmpty || a['medication'] == 'yes' || age >= 60 || a['pregnant'] == 'na';
    var goal = '${a['goal'] ?? 'maintain'}';
    var redirected = false;
    if (goal == 'lose' && bmi < 18.5) { goal = 'maintain'; redirected = true; }
    var pace = (goal == 'lose' || goal == 'gain') ? '${a['pace'] ?? 'standard'}' : 'gradual';
    if (cautious && pace == 'aggressive') pace = 'standard';
    var kcal = tdee; var dir = 0;
    final wantsLoss = goal == 'lose' || (goal == 'medical' && bmi >= 25) || (goal == 'wellness' && bmi >= 27);
    if (wantsLoss) { dir = -1; kcal = tdee - min(tdee * ({'gradual': .15, 'standard': .2, 'aggressive': .25}[pace] ?? .2), 1000); }
    if (goal == 'gain') { dir = 1; kcal = tdee + tdee * ({'gradual': .08, 'standard': .12, 'aggressive': .15}[pace] ?? .12); }
    final floor = gender == 'male' ? 1500 : gender == 'female' ? 1200 : 1350;
    final kcalR = (max(kcal, floor.toDouble()) / 10).round() * 10;
    final refKg = bmi > 30 ? 25 * m2 : kg;
    var pPerKg = goal == 'gain' ? 1.6 : dir < 0 ? 1.2 : 1.0;
    if (a['workouts'] == 'w35' || a['workouts'] == 'daily') pPerKg += .2;
    final protein = min(refKg * pPerKg, kcalR * .32 / 4).round();
    final carbPct = (conditions.contains('diabetes') || conditions.contains('pcos')) ? .40 : .48;
    var carbs = (kcalR * carbPct / 4).round();
    final fat = max(((kcalR - protein * 4 - carbs * 4) / 9).round(), (kcalR * .2 / 9).round());
    carbs = ((kcalR - protein * 4 - fat * 9) / 4).round();
    num? target = a['targetKg'] is num ? a['targetKg'] as num : double.tryParse('${a['targetKg'] ?? ''}');
    int? weeks; double rate = 0; var targetNote = '';
    final healthyMin = (18.5 * m2 * 10).round() / 10;
    if (dir != 0 && target != null) {
      if (dir < 0 && target < healthyMin) { targetNote = 'Your target is below the healthy range for your height, so I’ve set it to $healthyMin kg.'; target = healthyMin; }
      if ((dir < 0 && target < kg) || (dir > 0 && target > kg)) {
        rate = (tdee - kcalR).abs() * 7 / 7700;
        rate = dir < 0 ? min(rate, kg * .01) : min(max(rate, .2), .4);
        weeks = max(2, ((kg - target).abs() / rate).ceil());
      }
    }
    return {
      'bmr': bmr.round(), 'tdee': tdee.round(), 'kcal': kcalR, 'p': protein, 'c': carbs, 'f': fat, 'bmi': (bmi * 10).round() / 10,
      'dir': dir, 'pace': pace, 'weeks': weeks, 'target': target, 'rate': rate, 'targetNote': targetNote, 'goal': goal, 'redirected': redirected, 'healthyMin': healthyMin,
    };
  }

  static Map<String, String> bmiRead(double bmi) {
    if (bmi < 18.5) return {'label': 'Below the healthy range', 'text': 'Your plan focuses on nourishing, protein-rich meals to build strength, not on cutting calories.'};
    if (bmi < 25) return {'label': 'Healthy range', 'text': 'Great starting point. Your plan is about feeling stronger and more energetic, not just a number on the scale.'};
    if (bmi < 30) return {'label': 'Slightly above the healthy range', 'text': 'Very fixable with steady habits. A moderate, high-protein plan gets you there without feeling deprived.'};
    return {'label': 'Above the healthy range', 'text': 'Every kilo you lose here makes a real difference to energy and long-term health, and we’ll get there one week at a time.'};
  }

  /* ---------- meal selection ---------- */
  static List<String> _exclTerms(J a) => '${a['allergyOther'] ?? ''}'.toLowerCase().split(RegExp(r',|\band\b|/'))
      .map((s) => s.replaceAll(RegExp(r'allerg(y|ic)|to|intoleran(t|ce)'), '').trim()).where((s) => s.length > 2).toList();

  static bool eligible(J m, J a) {
    final pref = '${a['pref'] ?? 'veg'}';
    if (!(prefTypes[pref] ?? prefTypes['veg']!).contains(m['type'])) return false;
    if (pref == 'jain' && m['jain'] != true) return false;
    final allergies = _list(a['allergies']);
    for (final al in _list(m['al'])) { if (allergies.contains(al)) return false; }
    final text = '${m['name']} ${m['ing']}'.toLowerCase();
    for (final ex in _exclTerms(a)) { if (text.contains(ex.replaceAll(RegExp(r's$'), ''))) return false; }
    return true;
  }

  static double _score(J m, J a, J r) {
    var s = _rnd.nextDouble() * 1.5;
    final cuisines = _list(a['cuisines']), conditions = _list(a['conditions']), tags = _list(m['tags']);
    if (cuisines.isNotEmpty && !cuisines.contains('any') && cuisines.contains(m['cuisine'])) s += 2.5;
    for (final c in conditions) { if (condTag[c] != null && tags.contains(condTag[c])) s += 3; }
    if ((r['dir'] != 0 || a['workouts'] == 'w35' || a['workouts'] == 'daily') && tags.contains('highprotein')) s += 1.5;
    s += (_num(m['p']) * 4 / _num(m['kcal'], 1) - .18) * 8;
    if ((conditions.contains('diabetes') || conditions.contains('pcos')) && !tags.contains('lowgi')) s -= 2;
    if (conditions.any((c) => condTag[c] == 'heart') && !tags.contains('heart')) s -= 2;
    return s;
  }

  static J? pick(String slot, J a, J r, List<String> avoid, [Map<String, int>? used]) {
    var pool = menu.where((m) => m['slot'] == slot && eligible(m, a)).toList();
    if (pool.isEmpty) return null;
    final fresh = pool.where((m) => !avoid.contains(m['id'])).toList();
    if (fresh.isNotEmpty) pool = fresh;
    final scored = pool.map((m) => MapEntry(m, _score(m, a, r) - 2.2 * (used?[m['id']] ?? 0))).toList()..sort((x, y) => y.value.compareTo(x.value));
    return scored.first.key;
  }

  static J portion(J m, String slot, num kcal) {
    final t = (kcal * slotShare[slot]! / 10).round() * 10, s = t / _num(m['kcal'], 1);
    return {'meal': m, 'slot': slot, 'kcal': t, 'p': (_num(m['p']) * s).round(), 'c': (_num(m['c']) * s).round(), 'f': (_num(m['f']) * s).round()};
  }

  static List<J> buildDay(J a, J r, List<String> avoid, Map<String, int> used) {
    return ['b', 'l', 's', 'd'].map((slot) {
      final m = pick(slot, a, r, avoid, used);
      if (m == null) return <String, dynamic>{'slot': slot, 'missing': true};
      avoid.add(m['id']);
      used[m['id']] = (used[m['id']] ?? 0) + 1;
      return portion(m, slot, r['kcal'] as num);
    }).toList();
  }

  static List<List<J>> buildWeek(J a, J r) {
    final used = <String, int>{}; var prev = <String>[]; final week = <List<J>>[];
    for (var d = 0; d < 7; d++) {
      final day = buildDay(a, r, List.of(prev), used);
      prev = day.where((x) => x['missing'] != true).map((x) => '${(x['meal'] as J)['id']}').toList();
      week.add(day);
    }
    return week;
  }

  /* ---------- naming & copy ---------- */
  static String identity(J a, J r) {
    final parts = <String>[];
    final c = _list(a['conditions']).where((x) => condName[x] != null).toList();
    if (a['pregnant'] == 'yes') {
      parts.add('Pregnancy Nutrition');
    } else if (c.isNotEmpty) {
      parts.add(condName[c.first]!);
    } else {
      parts.add(goalName[r['goal']] ?? 'Balanced Wellness');
    }
    if (a['pregnant'] != 'yes' && (r['dir'] != 0 || a['workouts'] == 'w35' || a['workouts'] == 'daily') && !parts.first.contains('Protein')) parts.add('High Protein');
    if ((a['pref'] == 'jain' || a['pref'] == 'vegan') && parts.length < 3) parts.add(prefName[a['pref']]!);
    return parts.take(3).join(' · ');
  }

  static String listTxt(List<String> arr) => arr.length < 2 ? arr.join('') : '${arr.sublist(0, arr.length - 1).join(', ')} and ${arr.last}';

  static String note(J a, J r) {
    final why = <String>[];
    final conditions = _list(a['conditions']), cuisines = _list(a['cuisines']);
    final c = conditions.where((x) => condTxt[x] != null).map((x) => condTxt[x]!).toList();
    if (c.isNotEmpty) why.add('your ${listTxt(c)}');
    why.add({'sit': 'a mostly seated day', 'some': 'a moderately active day', 'active': 'an active routine', 'athlete': 'your athlete-level activity'}[a['activity']] ?? 'your routine');
    final dirN = (r['dir'] as num?) ?? 0;
    final goalTxt = dirN < 0 && r['target'] != null && r['weeks'] != null ? 'your goal of reaching ${r['target']} kg'
        : dirN > 0 ? 'your goal to build muscle'
        : {'maintain': 'your goal to eat clean', 'wellness': 'your wellness goal', 'medical': 'managing your health', 'lose': 'your weight-loss goal', 'gain': 'your goal to build muscle'}[r['goal']] ?? 'your goal';
    why.add(goalTxt);
    final style = <String>[];
    if (conditions.contains('diabetes') || conditions.contains('pcos')) style.add('low-GI');
    if (conditions.any((x) => condTag[x] == 'heart')) style.add('heart-healthy');
    if (r['dir'] != 0 || a['workouts'] == 'w35' || a['workouts'] == 'daily') style.add('high-protein');
    if (style.isEmpty) style.add('balanced');
    final cz = cuisines.where((x) => cuisineName[x] != null).map((x) => cuisineName[x]!).toList();
    final pref = '${a['pref'] ?? 'veg'}';
    var s = 'Based on ${listTxt(why)}, I’ve built a ${listTxt(style)} ${pref == 'jain' ? 'Jain' : (prefName[pref] ?? 'vegetarian').toLowerCase()} plan${cz.isNotEmpty ? ' around the ${listTxt(cz)} food you enjoy' : ''}.';
    if (r['redirected'] == true) s += ' Your BMI is already below the healthy range, so this plan helps you stay strong and nourished rather than lose weight.';
    return s;
  }

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static String timelineText(J r) {
    final weeks = r['weeks'];
    if (weeks == null) return '';
    final d = DateTime.now().add(Duration(days: (weeks as num).toInt() * 7));
    final part = d.day <= 10 ? 'early' : d.day <= 20 ? 'mid' : 'late';
    return 'At this pace, you could reach ${r['target']} kg by $part ${_months[d.month - 1]}${d.year != DateTime.now().year ? ' ${d.year}' : ''}.';
  }

  /// Rebuilds targets and the week after the person edits their details (same rules as the website).
  static J rebuild(J a) {
    final ca = Map<String, dynamic>.from(a);
    if (ca['pregnant'] == 'yes') ca['goal'] = 'maintain';
    final r = calc(ca);
    r['identity'] = identity(a, r);
    r['hideNums'] = a['pregnant'] == 'yes';
    r['note'] = r['hideNums'] == true
        ? 'During pregnancy and breastfeeding your needs change week to week, so there’s no calorie target or weight goal. Your meals focus on nourishing, protein-rich food.'
        : note(a, r);
    return r;
  }
}
