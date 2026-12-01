import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The top-level screen the user was last on, persisted so a restart or web
/// reload can reopen it instead of dumping the user back at the landing page.
enum AppRoute { home, setup, control }

/// Owns the login session and the scrap of navigation state needed to restore
/// the user's place.
///
/// Everything lives in [SharedPreferences] (localStorage on web, native prefs
/// on Android) so it survives both an app restart *and* a website reload —
/// unlike the sqflite database, which has no web backend.
///
/// Credentials use **register-on-first-use**: the first time a username is
/// seen, its password is stored (as a salted sha256 hash); later logins must
/// match. The session persists until [logout] is called explicitly.
class Session {
  Session._();
  static final Session instance = Session._();

  static const _kAccounts = 'kb_accounts'; // {username: passwordHash}
  static const _kUser = 'kb_session_user'; // currently logged-in username
  static const _kRoute = 'kb_nav_route';
  static const _kRobotName = 'kb_nav_robot_name';
  static const _kRobotAddr = 'kb_nav_robot_addr';

  // A fixed per-app salt. Not a secret — just keeps identical passwords from
  // hashing to the same well-known value in local storage.
  static const _salt = 'kleanbotics::v1';

  SharedPreferences? _prefs;

  /// Must be awaited once during app startup before any other member is used.
  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _p {
    final p = _prefs;
    if (p == null) {
      throw StateError('Session.init() must be awaited before use.');
    }
    return p;
  }

  // ---- Auth -----------------------------------------------------------------

  bool get isLoggedIn => _p.getString(_kUser) != null;
  String? get username => _p.getString(_kUser);

  Map<String, String> _accounts() {
    final raw = _p.getString(_kAccounts);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (e) {
      debugPrint('Session: corrupt accounts store: $e');
    }
    return {};
  }

  String _hash(String password) =>
      sha256.convert(utf8.encode('$_salt$password')).toString();

  /// Logs in [username], registering it on first use. Returns `null` on
  /// success or a human-readable error message otherwise.
  Future<String?> login(String username, String password) async {
    final name = username.trim();
    if (name.isEmpty) return 'Enter a username.';
    if (password.isEmpty) return 'Enter a password.';

    final accounts = _accounts();
    final hash = _hash(password);
    final existing = accounts[name];
    if (existing == null) {
      accounts[name] = hash;
      await _p.setString(_kAccounts, jsonEncode(accounts));
    } else if (existing != hash) {
      return 'Incorrect password for "$name".';
    }

    await _p.setString(_kUser, name);
    return null;
  }

  /// Clears the session (but keeps registered accounts so the user can log
  /// back in). Also drops saved navigation state.
  Future<void> logout() async {
    await _p.remove(_kUser);
    await clearRoute();
  }

  // ---- Navigation state -----------------------------------------------------

  AppRoute get route {
    switch (_p.getString(_kRoute)) {
      case 'setup':
        return AppRoute.setup;
      case 'control':
        return AppRoute.control;
      default:
        return AppRoute.home;
    }
  }

  String? get robotName => _p.getString(_kRobotName);
  String? get robotAddress => _p.getString(_kRobotAddr);

  /// Records the screen the user is on so it can be restored next launch.
  Future<void> saveRoute(
    AppRoute route, {
    String? robotName,
    String? robotAddress,
  }) async {
    await _p.setString(_kRoute, route.name);
    if (robotName != null) {
      await _p.setString(_kRobotName, robotName);
    }
    if (robotAddress != null) {
      await _p.setString(_kRobotAddr, robotAddress);
    } else if (robotName != null) {
      // Named robot with no address (preview/web): clear any stale address.
      await _p.remove(_kRobotAddr);
    }
  }

  Future<void> clearRoute() async {
    await _p.remove(_kRoute);
    await _p.remove(_kRobotName);
    await _p.remove(_kRobotAddr);
  }
}
