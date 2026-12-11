// Phone notifications through Firebase (the server already sends them: chat replies, plan updates, reminders,
// and new-client alerts for dieticians). Tapping one opens the right screen.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'state.dart';

final navKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class Push {
  static bool ready = false;
  static String token = '';
  /// Opens a notification's link: '/app/…' parts are native tabs, the rest are dieto.health pages.
  static void Function(String url)? open;
  static String? pendingUrl;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
      ready = true;
    } catch (_) { return; }   // built without Firebase config: the app works, just without phone alerts
    final m = FirebaseMessaging.instance;
    final sp = await SharedPreferences.getInstance();
    token = sp.getString('dieto_push_token') ?? '';
    m.onTokenRefresh.listen((t) { token = t; sp.setString('dieto_push_token', t); _sendAll(); });
    FirebaseMessaging.onMessageOpenedApp.listen((r) => _go(r.data['url']));
    final first = await m.getInitialMessage();
    if (first != null) pendingUrl = '${first.data['url'] ?? ''}';
    FirebaseMessaging.onMessage.listen((r) {
      // app is open: show a small banner (iOS shows its own)
      final n = r.notification; if (n == null) return;
      messengerKey.currentState?..hideCurrentSnackBar()..showSnackBar(SnackBar(
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(n.title ?? 'dietO', style: const TextStyle(fontWeight: FontWeight.w800)),
          if ((n.body ?? '').isNotEmpty) Text(n.body!, maxLines: 2, overflow: TextOverflow.ellipsis),
        ]),
        action: (r.data['url'] ?? '').toString().isEmpty ? null : SnackBarAction(label: 'Open', textColor: const Color(0xFFC8F169), onPressed: () => _go(r.data['url'])),
        duration: const Duration(seconds: 6),
      ));
    });
    await m.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
  }

  static void _go(dynamic url) { final u = '${url ?? ''}'; if (u.isEmpty) return; if (open != null) { open!(u); } else { pendingUrl = u; } }

  static Future<bool> _permission() async {
    if (!ready) return false;
    final s = await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
    if (s.authorizationStatus == AuthorizationStatus.denied) return false;
    if (token.isEmpty) {
      try {
        if (Platform.isIOS) { for (var i = 0; i < 10 && await FirebaseMessaging.instance.getAPNSToken() == null; i++) { await Future.delayed(const Duration(milliseconds: 500)); } }
        token = await FirebaseMessaging.instance.getToken() ?? '';
        if (token.isNotEmpty) (await SharedPreferences.getInstance()).setString('dieto_push_token', token);
      } catch (_) {}
    }
    return token.isNotEmpty;
  }

  static Future<void> registerUser() async {
    if (!AppState.I.signedIn || !await _permission()) return;
    _send({'role': 'user', '_u': AppState.I.token});
  }

  static Future<void> registerDietician(String dtoken) async {
    if (dtoken.isEmpty || !await _permission()) return;
    _send({'role': 'dietician', '_d': dtoken});
  }

  static void _sendAll() {
    if (AppState.I.signedIn) _send({'role': 'user', '_u': AppState.I.token});
    if (AppState.I.dtoken.isNotEmpty) _send({'role': 'dietician', '_d': AppState.I.dtoken});
  }

  static void _send(Map<String, dynamic> b) {
    if (token.isEmpty) return;
    http.post(Uri.parse('$kConsult?route=device'), headers: {'Content-Type': 'text/plain;charset=UTF-8'},
        body: jsonEncode({...b, 'token': token, 'platform': Platform.isIOS ? 'ios' : 'android'})).then((_) {}, onError: (_) {});
  }
}
