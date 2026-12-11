import 'dart:math';
import 'package:flutter/material.dart';
import 'engine.dart';
import 'state.dart';
import 'today.dart';
import 'ui.dart';
import 'web.dart';

class ProgressScreen extends StatefulWidget {
  final Widget? bell;
  const ProgressScreen({super.key, this.bell});
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  final _kg = TextEditingController(); String _err = '';

  List<J> get series {
    final s = AppState.I; final w = List<J>.from(s.weights)..sort((a, b) => '${a['d']}'.compareTo('${b['d']}'));
    return [{'d': s.plan!['start'], 'kg': s.A['kg'] ?? (w.isNotEmpty ? w.first['kg'] : 70)}, ...w];
  }

  void _save() {
    final v = double.tryParse(_kg.text.replaceAll(',', '.'));
    if (v == null || v < 30 || v > 250) { setState(() => _err = 'Please enter your weight in kg.'); return; }
    final s = AppState.I; final d = ymd(DateTime.now()); final kg = (v * 10).round() / 10;
    s.weights.removeWhere((w) => w['d'] == d); s.weights.add({'d': d, 'kg': kg}); s.saveWeights(); s.ping({'current_kg': kg});
    setState(() => _err = ''); FocusScope.of(context).unfocus(); toast(context, 'Saved: $kg kg');
  }

  Future<void> _edit(J w) async {
    final c = TextEditingController(text: '${w['kg']}');
    final v = await showDialog<double>(context: context, builder: (ctx) => AlertDialog(
          title: Text('Weight on ${shortDate(parseYmd('${w['d']}'))}'),
          content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(suffixText: 'kg')),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, double.tryParse(c.text.replaceAll(',', '.'))), child: const Text('Save'))]));
    if (v == null) return;
    if (v < 30 || v > 250) { if (mounted) toast(context, 'Please enter a weight between 30 and 250 kg'); return; }
    w['kg'] = (v * 10).round() / 10; AppState.I.saveWeights(); if (mounted) toast(context, 'Updated');
  }

  Future<void> _delete(J w) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text('Delete the ${w['kg']} kg entry?'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
    if (ok != true) return;
    AppState.I.weights.remove(w); AppState.I.saveWeights(); if (mounted) toast(context, 'Deleted');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I; final ser = series; final now = (ser.last['kg'] as num).toDouble(), start = (ser.first['kg'] as num).toDouble();
    final ch = ((now - start) * 10).round() / 10;
    if (_kg.text.isEmpty) _kg.text = '$now';
    final cm = ((s.A['cm'] as num?) ?? 165).toDouble(); final bmi = (now / pow(cm / 100, 2) * 10).round() / 10; final br = Engine.bmiRead(bmi);
    final adh = s.adherence(); final hist = List<J>.from(s.weights)..sort((a, b) => '${b['d']}'.compareTo('${a['d']}'));
    return ScreenPage(
      header: TopHeader(title: 'Your progress', sub: s.R['target'] != null && s.R['weeks'] != null ? Engine.timelineText(s.R) : 'Log your weight once a week, same time of day.', action: widget.bell),
      children: [
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.monitor_weight_rounded, 'Log today’s weight'),
          Row(children: [
            Expanded(child: TextField(controller: _kg, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(suffixText: 'kg'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            const SizedBox(width: 10),
            SizedBox(width: 100, child: FilledButton(onPressed: _save, child: const Text('Save'))),
          ]),
          if (_err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_err, style: const TextStyle(color: C.red, fontWeight: FontWeight.w600))),
        ])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [for (final n in [['$start', 'start (kg)'], ['$now', 'now (kg)'], ['${ch > 0 ? '+' : ''}$ch', 'change (kg)']])
            Expanded(child: Column(children: [Text(n[0], style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22)), Text(n[1], style: const TextStyle(fontSize: 12, color: C.mute, fontWeight: FontWeight.w600))]))]),
          const SizedBox(height: 14),
          SizedBox(height: 170, child: CustomPaint(painter: WeightChart(ser, (s.R['target'] as num?)?.toDouble(), (s.R['weeks'] as num?)?.toInt()))),
          if (s.weights.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Sub('Your chart fills in as you log your weight.')),
        ])),
        if (!s.hideNums) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle(Icons.explore_rounded, 'BMI now: $bmi'),
          Text.rich(TextSpan(children: [TextSpan(text: '${br['label']}. ', style: const TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: br['text'])]), style: const TextStyle(fontSize: 14.5, color: C.ink2, height: 1.45)),
          const SizedBox(height: 8),
          GestureDetector(onTap: () => openWeb(context, '/legal/sources.html', title: 'Health sources'), child: const Text('BMI ranges: World Health Organization · all sources', style: TextStyle(color: C.g700, fontWeight: FontWeight.w700, fontSize: 12.5))),
        ])),
        if (adh['pct'] != null) CardBox(child: Row(children: [
          Container(width: 64, height: 64, alignment: Alignment.center, decoration: const BoxDecoration(color: C.mint, shape: BoxShape.circle),
              child: Text('${adh['pct']}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: C.g700))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Meals followed this week', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Sub('${adh['done']} eaten · ${adh['swap']} replaced · ${adh['skip']} skipped'),
          ])),
        ])),
        const MealPhotos(),
        if (hist.isNotEmpty) CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.show_chart_rounded, 'History'),
          for (final w in hist.take(12)) Row(children: [
            Expanded(child: Text('${weekdays[parseYmd('${w['d']}').weekday - 1].substring(0, 3)}, ${shortDate(parseYmd('${w['d']}'))}', style: const TextStyle(color: C.ink2))),
            Text('${w['kg']} kg', style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(icon: const Icon(Icons.edit_rounded, size: 19, color: C.mute), onPressed: () => _edit(w)),
            IconButton(icon: const Icon(Icons.delete_outline_rounded, size: 20, color: C.red), onPressed: () => _delete(w)),
          ]),
        ])),
        Disclaimer('General nutrition guidance, not medical advice.', onSources: () => openWeb(context, '/legal/sources.html', title: 'Health sources')),
      ],
    );
  }
}

class WeightChart extends CustomPainter {
  final List<J> s; final double? target; final int? weeks;
  WeightChart(this.s, this.target, this.weeks);
  @override
  void paint(Canvas c, Size z) {
    const pl = 34.0, pr = 10.0, pt = 12.0, pb = 22.0;
    final t0 = parseYmd('${s.first['d']}'), last = parseYmd('${s.last['d']}');
    final span = max(14, dayDiff(t0, last) + 7).toDouble();
    final vals = s.map((p) => (p['kg'] as num).toDouble()).toList(); if (target != null) vals.add(target!);
    final lo = (vals.reduce(min) - 1).floorToDouble(), hi = (vals.reduce(max) + 1).ceilToDouble();
    double x(String d) => pl + dayDiff(t0, parseYmd(d)) / span * (z.width - pl - pr);
    double y(double v) => pt + (hi - v) / (hi - lo) * (z.height - pt - pb);
    final grid = Paint()..color = C.line..strokeWidth = 1;
    void label(String t, Offset o, {Color col = C.mute, TextAlign al = TextAlign.right, FontWeight w = FontWeight.w500}) {
      final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontSize: 10, color: col, fontWeight: w)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(al == TextAlign.right ? o.dx - tp.width : o.dx, o.dy - tp.height / 2));
    }
    for (var k = 0; k <= 3; k++) { final v = lo + (hi - lo) * k / 3, yy = y(v); c.drawLine(Offset(pl, yy), Offset(z.width - pr, yy), grid); label('${v.round()}', Offset(pl - 6, yy)); }
    if (target != null) {
      final ty = y(target!); final dash = Paint()..color = const Color(0xFF8CC63F)..strokeWidth = 2;
      for (var xx = pl; xx < z.width - pr; xx += 10) { c.drawLine(Offset(xx, ty), Offset(min(xx + 5, z.width - pr), ty), dash); }
      label('Goal ${target!} kg', Offset(z.width - pr, ty - 9), col: C.g600, w: FontWeight.w700);
    }
    final path = Path();
    for (var i = 0; i < s.length; i++) { final o = Offset(x('${s[i]['d']}'), y((s[i]['kg'] as num).toDouble())); if (i == 0) { path.moveTo(o.dx, o.dy); } else { path.lineTo(o.dx, o.dy); } }
    c.drawPath(path, Paint()..color = C.g700..strokeWidth = 3..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    for (var i = 0; i < s.length; i++) {
      final o = Offset(x('${s[i]['d']}'), y((s[i]['kg'] as num).toDouble())); final lastP = i == s.length - 1;
      c.drawCircle(o, lastP ? 6 : 4.5, Paint()..color = Colors.white); c.drawCircle(o, lastP ? 5 : 3.5, Paint()..color = lastP ? const Color(0xFF8CC63F) : C.g700);
    }
    label(shortDate(t0), Offset(pl, z.height - 6), al: TextAlign.left); label(shortDate(last), Offset(z.width - pr, z.height - 6));
  }
  @override
  bool shouldRepaint(WeightChart old) => true;
}
