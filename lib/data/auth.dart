import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

class Profile {
  final String id;
  final String fullName;
  final String email;
  final String? avatarUrl;
  final bool isPro;
  const Profile({required this.id, required this.fullName, required this.email, this.avatarUrl, this.isPro = false});

  factory Profile.fromRow(Map<String, dynamic> r) => Profile(
        id: r['id'].toString(),
        fullName: (r['full_name'] ?? '').toString(),
        email: (r['email'] ?? '').toString(),
        avatarUrl: r['avatar_url']?.toString(),
        isPro: r['is_pro'] == true,
      );
}

class AuthException implements Exception {
  final String code; // cancelled | no_token | network | config | unknown
  final String? detail;
  const AuthException(this.code, [this.detail]);
  @override
  String toString() => 'AuthException($code${detail != null ? ': $detail' : ''})';
}

/// Google Sign-In (native, Credential Manager) → Supabase Auth → `profiles`.
class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  SupabaseClient get _db => Supabase.instance.client;
  final GoogleSignIn _google = GoogleSignIn.instance;
  bool _googleReady = false;
  StreamSubscription<AuthState>? _sub;

  Profile? profile;
  bool busy = false;

  User? get user => AppConfig.hasSupabase ? _db.auth.currentUser : null;
  bool get signedIn => user != null;
  bool get isPro => profile?.isPro ?? false;

  Future<void> init() async {
    _sub = _db.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedOut) {
        profile = null;
        notifyListeners();
      } else if (s.event == AuthChangeEvent.signedIn && s.session != null) {
        // Covers the browser flow too: write name / e-mail / avatar from Google.
        final u = s.session!.user;
        _upsertProfile(u).then((_) => refreshProfile());
      } else if (s.session != null && profile == null) {
        refreshProfile();
      }
    });
    if (signedIn) unawaited(refreshProfile());
  }

  Future<void> _ensureGoogle() async {
    if (_googleReady) return;
    await _google.initialize(serverClientId: AppConfig.googleServerClientId);
    _googleReady = true;
  }

  Future<void> signInWithGoogle() async {
    if (busy) return;
    busy = true;
    notifyListeners();
    try {
      final GoogleSignInAccount account;
      final started = DateTime.now();
      try {
        await _ensureGoogle();
        account = await _google.authenticate(scopeHint: const ['email', 'profile']);
      } on GoogleSignInException catch (e) {
        // A "cancel" that comes back instantly (no account picker shown) means
        // the Android OAuth client / SHA-1 is not set up. Configuration errors
        // too. In both cases fall back to the browser flow, which needs neither.
        final instant = DateTime.now().difference(started) < const Duration(seconds: 3);
        if (e.code == GoogleSignInExceptionCode.canceled && !instant) throw const AuthException('cancelled');
        debugPrint('Native Google sign-in unavailable (${e.code}), using browser: ${e.description}');
        await _browserSignIn();
        return;
      } catch (e) {
        debugPrint('Native Google sign-in failed, using browser: $e');
        await _browserSignIn();
        return;
      }
      final idToken = account.authentication.idToken;
      if (idToken == null) throw const AuthException('no_token');
      // accessToken is optional for Supabase; fetch it silently if already granted.
      String? accessToken;
      try {
        accessToken = (await account.authorizationClient.authorizationForScopes(const ['email', 'profile']))?.accessToken;
      } catch (_) {}

      final res = await _db.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken, accessToken: accessToken);
      final u = res.user;
      if (u == null) throw const AuthException('unknown', 'no user');
      await _upsertProfile(u, name: account.displayName, email: account.email, avatar: account.photoUrl);
      await refreshProfile();
    } on AuthException {
      rethrow;
    } on AuthApiException catch (e) {
      throw AuthException('config', e.message);
    } catch (e) {
      final msg = e.toString();
      throw AuthException(msg.contains('SocketException') || msg.contains('Failed host lookup') ? 'network' : 'unknown', msg);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Google sign-in in the browser (Supabase OAuth). The session comes back
  /// through the deep link [AppConfig.authRedirect]; onAuthStateChange then
  /// creates the profile row.
  Future<void> _browserSignIn() async {
    final ok = await _db.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: AppConfig.authRedirect,
      authScreenLaunchMode: LaunchMode.externalApplication,
      queryParams: const {'prompt': 'select_account'},
    );
    if (!ok) throw const AuthException('unknown', 'browser not opened');
  }

  /// Creates / updates the user's row. `is_pro` is never written from the
  /// client — it is set server-side after a verified purchase.
  Future<void> _upsertProfile(User u, {String? name, String? email, String? avatar}) async {
    final meta = u.userMetadata ?? const {};
    final row = {
      'id': u.id,
      'full_name': name ?? meta['full_name'] ?? meta['name'] ?? '',
      'email': email ?? u.email ?? '',
      'avatar_url': avatar ?? meta['avatar_url'] ?? meta['picture'],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      await _db.from(AppConfig.profilesTable).upsert(row, onConflict: 'id');
    } on PostgrestException catch (e) {
      // Older schema without updated_at → retry without it.
      if (e.message.contains('updated_at')) {
        row.remove('updated_at');
        await _db.from(AppConfig.profilesTable).upsert(row, onConflict: 'id');
      } else {
        debugPrint('profiles upsert failed: ${e.message}');
      }
    }
  }

  Future<void> refreshProfile() async {
    final u = user;
    if (u == null) return;
    try {
      final r = await _db
          .from(AppConfig.profilesTable)
          .select('id, full_name, email, avatar_url, is_pro')
          .eq('id', u.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));
      final meta = u.userMetadata ?? const {};
      profile = r != null
          ? Profile.fromRow(r)
          : Profile(
              id: u.id,
              fullName: (meta['full_name'] ?? meta['name'] ?? '').toString(),
              email: u.email ?? '',
              avatarUrl: (meta['avatar_url'] ?? meta['picture'])?.toString(),
            );
    } catch (e) {
      debugPrint('profile load failed: $e');
      final meta = u.userMetadata ?? const {};
      profile ??= Profile(
        id: u.id,
        fullName: (meta['full_name'] ?? meta['name'] ?? '').toString(),
        email: u.email ?? '',
        avatarUrl: (meta['avatar_url'] ?? meta['picture'])?.toString(),
      );
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await _ensureGoogle();
      await _google.signOut();
    } catch (_) {}
    await _db.auth.signOut();
    profile = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
