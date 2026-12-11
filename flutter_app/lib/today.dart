import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'api.dart';
import 'engine.dart';
import 'meals.dart';
import 'state.dart';
import 'ui.dart';
import 'web.dart';

String greet() { final h = DateTime.now().hour; return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening'; }

class TodayScreen extends StatelessWidget {
  final Widget? bell;
  const TodayScreen({super.key, this.bell});
  @override
  Widget build(BuildContext context) {
    final s = AppState.I; final di = s.todayIdx; final day = s.week[di]; final d = ymd(DateTime.now());
    final log = s.dayLog(d); final done = (log['done'] as Map?) ?? {};
    final planned = day.where((x) => x['missing'] != true).toList();
    final eaten = planned.where((x) => mstate(done[x['slot']]) == 'done').toList();
    final ek = eaten.fold<num>(0, (t, x) => t + (x['kcal'] as num)), ep = eaten.fold<num>(0, (t, x) => t + (x['p'] as num));
    final kcal = (s.R['kcal'] as num?) ?? 1, prot = (s.R['p'] as num?) ?? 1;
    final frac = s.hideNums ? eaten.length / max(1, planned.length) : min(1.0, ek / kcal);
    final b = boostFor(day);
    final water = (log['water'] as num?)?.toInt() ?? 0;
    final st = s.streak(); final adh = s.adherence();
    return ScreenPage(
      header: TopHeader(title: '${greet()}${s.firstName.isEmpty ? '' : ', ${s.firstName}'}', sub: '${longDate(DateTime.now())} · Day ${di + 1} of your plan', chip: '${s.R['identity'] ?? ''}', action: bell),
      children: [
        CardBox(color: C.g800, child: Column(children: [
          Row(children: [
            SizedBox(width: 116, height: 116, child: CustomPaint(painter: Ring(frac.toDouble()), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(s.hideNums ? '${eaten.length}/${planned.length}' : inr(ek), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              Text(s.hideNums ? 'meals' : 'of ${inr(kcal)} kcal', style: TextStyle(color: Colors.white.withValues(alpha: .7), fontSize: 11.5, fontWeight: FontWeight.w600)),
            ])))),
            const SizedBox(width: 18),
            Expanded(child: Column(children: [
              if (!s.hideNums) _bar('Protein', '$ep / ${prot}g', ep / prot, C.lime),
              _bar('Meals eaten', '${eaten.length} / ${planned.length}', eaten.length / max(1, planned.length), const Color(0xFF8CC63F)),
            ])),
          ]),
          const SizedBox(height: 10),
          GestureDetector(onTap: () => openWeb(context, '/legal/sources.html', title: 'Health sources'),
              child: const Row(children: [Icon(Icons.menu_book_rounded, size: 16, color: C.lime), SizedBox(width: 6), Text('How we set these targets · Sources', style: TextStyle(color: C.lime, fontWeight: FontWeight.w700, fontSize: 13))])),
        ])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const CardTitle(Icons.restaurant_rounded, 'Today’s meals'),
          for (var i = 0; i < day.length; i++) MealRow(x: day[i], dayIdx: di, index: i, date: d),
          if (b != null) BoostNote(b),
          const Padding(padding: EdgeInsets.only(top: 10), child: Sub('Tap the circle when you’ve eaten a meal (tap again to mark skipped or replaced). Tap a meal for its recipe.')),
        ])),
        if (adh['pct'] != null) CardBox(child: Row(children: [
          Container(width: 64, height: 64, alignment: Alignment.center, decoration: const BoxDecoration(color: C.mint, shape: BoxShape.circle),
              child: Text('${adh['pct']}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: C.g700))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('This week', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Sub('${adh['done']} eaten · ${adh['swap']} replaced · ${adh['skip']} skipped'),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (adh['pct'] as int) / 100, minHeight: 9, color: C.g700, backgroundColor: C.mint)),
          ])),
        ])),
        CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle(Icons.water_drop_rounded, 'Water · $water of 8 glasses'),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var g = 1; g <= 8; g++) Expanded(child: GestureDetector(
              onTap: () => s.setWater(d, water == g ? g - 1 : g),
              child: Container(height: 44, margin: const EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: g <= water ? const Color(0xFF2B8CD6) : const Color(0xFFEAF3FB), borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.local_drink_rounded, color: g <= water ? Colors.white : const Color(0xFF9CC3E6), size: 20)),
            )),
          ]),
        ])),
        CardBox(child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFFFEFE0), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.local_fire_department_rounded, color: Color(0xFFE8731A))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$st-day streak', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Sub(st > 0 ? 'Days in a row with every meal ticked. Keep it going!' : 'Tick all of today’s meals to start your streak.'),
          ])),
        ])),
        CardBox(color: C.lime, onTap: () => openWeb(context, '/consult/', title: 'Talk to a dietician'), child: const Row(children: [
          Icon(Icons.chat_bubble_rounded, color: C.g900, size: 28), SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Talk to a dietician', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: C.g900)),
            Text('First 5 minutes free · real, verified dieticians', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: C.g900)),
          ])),
          Icon(Icons.chevron_right_rounded, color: C.g900),
        ])),
        const MealPhotos(),
        Disclaimer('General nutrition guidance, not medical advice. Follow your doctor’s advice if you have a medical condition.', onSources: () => openWeb(context, '/legal/sources.html', title: 'Health sources')),
      ],
    );
  }

  Widget _bar(String l, String v, num f, Color col) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Text(l, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)), const Spacer(), Text(v, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))]),
        const SizedBox(height: 6),
        ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: f.clamp(0, 1).toDouble(), minHeight: 8, color: col, backgroundColor: Colors.white.withValues(alpha: .15))),
      ]));
}

class Ring extends CustomPainter {
  final double f; Ring(this.f);
  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2 - 7, o = Offset(s.width / 2, s.height / 2);
    c.drawCircle(o, r, Paint()..color = Colors.white.withValues(alpha: .14)..style = PaintingStyle.stroke..strokeWidth = 11);
    final p = Paint()..shader = const SweepGradient(colors: [Color(0xFF8CC63F), C.lime, Color(0xFF8CC63F)]).createShader(Rect.fromCircle(center: o, radius: r))
      ..style = PaintingStyle.stroke..strokeWidth = 11..strokeCap = StrokeCap.round;
    if (f > 0) c.drawArc(Rect.fromCircle(center: o, radius: r), -pi / 2, 2 * pi * f.clamp(0.0, 1.0), false, p);
  }
  @override
  bool shouldRepaint(Ring old) => old.f != f;
}

/// Meal photos for the dietician (the same list the website shows).
class MealPhotos extends StatefulWidget {
  const MealPhotos({super.key});
  @override
  State<MealPhotos> createState() => _MealPhotosState();
}

class _MealPhotosState extends State<MealPhotos> {
  List<J> _photos = []; bool _busy = false;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    if (!AppState.I.signedIn) return;
    try { final r = await Api.call('my_meal_photos'); if (mounted) setState(() => _photos = ((r['photos'] as List?) ?? []).map((e) => (e as Map).cast<String, dynamic>()).take(7).toList()); } catch (_) {}
  }
  Future<void> _add() async {
    if (!AppState.I.signedIn) { toast(context, 'Sign in first, in Me'); return; }
    final src = await sheet<ImageSource>(context, (c) => [
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]);
    if (src == null) return;
    final f = await ImagePicker().pickImage(source: src, maxWidth: 1400, maxHeight: 1400, imageQuality: 82);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final h = DateTime.now().hour; final slot = h < 11 ? 'b' : h < 12 ? 'm' : h < 16 ? 'l' : h < 19 ? 's' : 'd';
      final d = await Api.uploadMealPhoto(File(f.path), slot);
      if (d['photo'] is Map) setState(() => _photos.insert(0, (d['photo'] as Map).cast<String, dynamic>()));
      if (mounted) toast(context, 'Photo saved for your dietician');
    } catch (e) { if (mounted) toast(context, '$e'); }
    if (mounted) setState(() => _busy = false);
  }
  Future<void> _del(J p) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Delete this meal photo?'), content: const Text('Your dietician won’t see it any more.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
    if (ok != true) return;
    try { await Api.call('meal_photo_del', {'id': p['id']}); setState(() => _photos.remove(p)); if (mounted) toast(context, 'Photo deleted'); } catch (e) { if (mounted) toast(context, '$e'); }
  }
  @override
  Widget build(BuildContext context) {
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const CardTitle(Icons.photo_camera_rounded, 'Meal photos'),
      const Padding(padding: EdgeInsets.only(bottom: 10), child: Sub('Snap what you eat. Your dietician reviews them in your next chat.')),
      GridView.count(crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 8, crossAxisSpacing: 8, children: [
        InkWell(onTap: _busy ? null : _add, borderRadius: BorderRadius.circular(12), child: Container(decoration: BoxDecoration(color: C.mint, borderRadius: BorderRadius.circular(12)),
            child: _busy ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))) : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_a_photo_rounded, color: C.g700), Text('Add', style: TextStyle(fontWeight: FontWeight.w700, color: C.g700, fontSize: 12))]))),
        for (final p in _photos) Stack(fit: StackFit.expand, children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network('$kBase/api/${p['url']}', fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: C.mint))),
          Positioned(top: 2, right: 2, child: GestureDetector(onTap: () => _del(p), child: Container(decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle), padding: const EdgeInsets.all(3), child: const Icon(Icons.close_rounded, size: 14, color: Colors.white)))),
        ]),
      ]),
    ]));
  }
}
