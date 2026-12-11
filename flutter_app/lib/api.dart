// Talks to the existing dietO server (the same PHP API the website and the old app use).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

const kBase = 'https://dieto.health';
const kConsult = '$kBase/api/consult.php';
const kLead = '$kBase/api/dieto-lead.php';

class ApiError implements Exception {
  final String message; final int status; final Map<String, dynamic> data;
  ApiError(this.message, [this.status = 0, this.data = const {}]);
  @override
  String toString() => message;
}

class Api {
  static String userToken = '';
  static void Function()? onSignedOut;

  static String _friendly(Object e) => e is SocketException || e is TimeoutException
      ? 'Couldn’t reach dietO. Check your internet and try again.'
      : 'Something went wrong. Please try again.';

  /// consult.php?route=… : accounts, chats, wallet, notifications, progress.
  static Future<Map<String, dynamic>> call(String route, [Map<String, dynamic> body = const {}]) async {
    final b = Map<String, dynamic>.from(body);
    if (userToken.isNotEmpty && !b.containsKey('_u')) b['_u'] = userToken;
    http.Response r;
    try {
      r = await http.post(Uri.parse('$kConsult?route=$route'), headers: {'Content-Type': 'text/plain;charset=UTF-8'}, body: jsonEncode(b)).timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ApiError(_friendly(e));
    }
    Map<String, dynamic> d = {};
    try { d = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>(); } catch (_) {}
    if (r.statusCode == 401 && d['error'] == 'signed out') onSignedOut?.call();
    if (r.statusCode >= 400) throw ApiError('${d['error'] ?? 'Something went wrong. Please try again.'}', r.statusCode, d);
    return d;
  }

  /// dieto-lead.php : plan save / restore / PDF and the sign-up record (same endpoint as the website).
  static Future<http.Response> lead(String route, Map<String, dynamic> body) async {
    try {
      return await http.post(Uri.parse(route.isEmpty ? kLead : '$kLead?route=$route'),
          headers: {'Content-Type': 'text/plain;charset=UTF-8', 'Origin': kBase}, body: jsonEncode(body)).timeout(const Duration(seconds: 25));
    } catch (e) {
      throw ApiError(_friendly(e));
    }
  }

  static Future<Map<String, dynamic>> leadJson(String route, Map<String, dynamic> body) async {
    final r = await lead(route, body);
    Map<String, dynamic> d = {};
    try { d = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>(); } catch (_) {}
    if (r.statusCode >= 400) throw ApiError('${d['error'] ?? 'Something went wrong.'}', r.statusCode, d);
    return d;
  }

  /// Meal photo upload (multipart, same route as the website).
  static Future<Map<String, dynamic>> uploadMealPhoto(File f, String slot) async {
    final req = http.MultipartRequest('POST', Uri.parse('$kConsult?route=meal_photo'))
      ..fields['slot'] = slot
      ..fields['_u'] = userToken
      ..files.add(await http.MultipartFile.fromPath('file', f.path, filename: 'meal.jpg'));
    try {
      final s = await req.send().timeout(const Duration(seconds: 60));
      final r = await http.Response.fromStream(s);
      final d = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>();
      if (r.statusCode >= 400) throw ApiError('${d['error'] ?? 'Upload failed'}', r.statusCode);
      return d;
    } on ApiError { rethrow; } catch (e) { throw ApiError(_friendly(e)); }
  }

  /// MSG91 OTP widget (used when the server's sign-in runs through MSG91): send and verify the code from the app.
  static Future<String> msg91Send(Map<String, dynamic> w, String phone) async {
    final d = await _m91('sendOtp', {'widgetId': w['id'], 'tokenAuth': w['token'], 'identifier': '91$phone'});
    return '${d['message'] ?? ''}';
  }
  static Future<void> msg91Retry(Map<String, dynamic> w, String reqId) async {
    await _m91('retryOtp', {'widgetId': w['id'], 'tokenAuth': w['token'], 'reqId': reqId});
  }
  static Future<String> msg91Verify(Map<String, dynamic> w, String reqId, String otp) async {
    final d = await _m91('verifyOtp', {'widgetId': w['id'], 'tokenAuth': w['token'], 'reqId': reqId, 'otp': otp});
    return '${d['message'] ?? d['access-token'] ?? ''}';
  }
  static Future<Map<String, dynamic>> _m91(String path, Map<String, dynamic> body) async {
    http.Response r;
    try {
      r = await http.post(Uri.parse('https://control.msg91.com/api/v5/widget/$path'), headers: {'Content-Type': 'application/json', 'Accept': 'application/json'}, body: jsonEncode(body)).timeout(const Duration(seconds: 20));
    } catch (e) { throw ApiError(_friendly(e)); }
    Map<String, dynamic> d = {};
    try { d = (jsonDecode(r.body) as Map).cast<String, dynamic>(); } catch (_) {}
    if (r.statusCode >= 400 || d['type'] == 'error') throw ApiError('${d['message'] ?? 'Couldn’t send the code. Please try again.'}');
    return d;
  }
}
