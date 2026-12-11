// dietO look: colours, type, and the small building blocks every screen uses.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class C {
  static const g900 = Color(0xFF0B3B26), g800 = Color(0xFF0F4A30), g700 = Color(0xFF146C43), g600 = Color(0xFF1C8452);
  static const lime = Color(0xFFC8F169), mint = Color(0xFFE3F1E8), bg = Color(0xFFF3F8F4), line = Color(0xFFDCE7E0);
  static const ink = Color(0xFF0F1F17), ink2 = Color(0xFF3D4F46), mute = Color(0xFF4F6359), amber = Color(0xFFE8A317), red = Color(0xFFA12D20);
}

ThemeData dietoTheme() {
  final base = ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: C.g700, primary: C.g700, surface: Colors.white), scaffoldBackgroundColor: C.bg);
  final tt = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(bodyColor: C.ink, displayColor: C.ink);
  return base.copyWith(
    textTheme: tt,
    appBarTheme: const AppBarTheme(backgroundColor: C.g900, foregroundColor: Colors.white, elevation: 0),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: C.g700, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 15.5))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: C.g700, minimumSize: const Size.fromHeight(48), side: const BorderSide(color: C.line, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 15))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.g700, width: 1.8))),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: Colors.white, indicatorColor: C.mint, elevation: 3,
        labelTextStyle: WidgetStatePropertyAll(GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.g900),
  );
}

void toast(BuildContext context, String t) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(t), duration: const Duration(milliseconds: 2200)));
}

/// The dark green top of every main screen: logo, an optional chip and bell, then title and subtitle.
class TopHeader extends StatelessWidget {
  final String title; final String? sub; final String? chip; final Widget? action;
  const TopHeader({super.key, required this.title, this.sub, this.chip, this.action});
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      color: C.g900,
      padding: EdgeInsets.fromLTRB(18, top + 10, 18, 46),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Image.asset('assets/logo-light.png', height: 26, errorBuilder: (_, __, ___) => const Text('dietO', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20))),
          const Spacer(),
          if (chip != null && chip!.isNotEmpty)
            Flexible(child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
                child: Text(chip!, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.lime, fontWeight: FontWeight.w700, fontSize: 12)))),
          if (action != null) action!,
        ]),
        const SizedBox(height: 16),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -.3)),
        if (sub != null && sub!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(sub!, style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: 14, fontWeight: FontWeight.w500))),
      ]),
    );
  }
}

/// A scrolling screen: header, then cards that overlap it slightly.
class ScreenPage extends StatelessWidget {
  final TopHeader header; final List<Widget> children; final Future<void> Function()? onRefresh;
  const ScreenPage({super.key, required this.header, required this.children, this.onRefresh});
  @override
  Widget build(BuildContext context) {
    final list = ListView(padding: EdgeInsets.zero, children: [
      header,
      Transform.translate(offset: const Offset(0, -30), child: Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
    ]);
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, color: C.g700, child: list);
  }
}

class CardBox extends StatelessWidget {
  final Widget child; final EdgeInsets padding; final Color? color; final VoidCallback? onTap;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.onTap});
  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: color ?? Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: C.g900.withValues(alpha: .06), blurRadius: 14, offset: const Offset(0, 3))]),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box;
    return GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: box);
  }
}

class CardTitle extends StatelessWidget {
  final IconData icon; final String text; final Widget? trailing;
  const CardTitle(this.icon, this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [Icon(icon, size: 20, color: C.g700), const SizedBox(width: 8), Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))), if (trailing != null) trailing!]),
      );
}

class Sub extends StatelessWidget {
  final String text; final TextAlign? align;
  const Sub(this.text, {super.key, this.align});
  @override
  Widget build(BuildContext context) => Text(text, textAlign: align, style: const TextStyle(color: C.mute, fontSize: 13, height: 1.45));
}

class Disclaimer extends StatelessWidget {
  final String text; final VoidCallback? onSources;
  const Disclaimer(this.text, {super.key, this.onSources});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 20),
        child: Wrap(children: [
          Text('$text ', style: const TextStyle(color: C.mute, fontSize: 11.5, height: 1.5)),
          if (onSources != null) GestureDetector(onTap: onSources, child: const Text('Sources for these recommendations', style: TextStyle(color: C.g700, fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.5))),
        ]),
      );
}

Future<T?> sheet<T>(BuildContext context, List<Widget> Function(BuildContext) build) => showModalBottomSheet<T>(
      context: context, isScrollControlled: true, backgroundColor: Colors.white, showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: build(c))))),
    );

String inr(num n) {
  final s = n.round().toString();
  if (s.length <= 3) return s;
  final last3 = s.substring(s.length - 3); var rest = s.substring(0, s.length - 3); final parts = <String>[];
  while (rest.length > 2) { parts.insert(0, rest.substring(rest.length - 2)); rest = rest.substring(0, rest.length - 2); }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
String longDate(DateTime d) => '${weekdays[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
String shortDate(DateTime d) => '${d.day} ${months[d.month - 1].substring(0, 3)}';
