// auth.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import 'screens/api_service.dart';

typedef AppUser = ({String id, String email});

/// The sign-in service. Tests replace it with a fake.
abstract class AuthBackend {
  Stream<AppUser?> get users;
  bool get hasGoogle;
  Future<String?> token();
  Future<void> signIn(String email, String password);

  /// Returns false if the user must first confirm their email address.
  Future<bool> signUp(String email, String password);
  Future<void> signInWithGoogle();
  Future<void> signOut();
}

/// Who is using the app, and their favourite places.
///
/// Without Supabase settings there are no accounts and everyone is a guest.
class Auth {
  Auth._();

  static const _guestKey = 'guest';
  static AuthBackend? backend;
  static final user = ValueNotifier<AppUser?>(null);
  static final guest = ValueNotifier(false);
  static final favourites = ValueNotifier<Set<String>>(const {});

  /// What to tell someone who arrived from an email link but is not signed in.
  static final linkNotice = ValueNotifier<String?>(null);
  static StreamSubscription<AppUser?>? _subscription;

  /// Explains the address that Supabase sent the user back to.
  static String? explainLink(Uri address) {
    final link = '${address.query}&${address.fragment}';
    if (link.contains('error_code=') || link.contains('error=')) {
      return 'That link has expired or was already used. If you have confirmed '
          'your email address, sign in below.';
    }
    if (link.contains('code=')) {
      return 'If you came from a confirmation email, your address is confirmed. '
          'Sign in below.';
    }
    return null;
  }

  static bool get enabled => backend != null;

  static Future<void> load() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_KEY');
    if (url.isEmpty || key.isEmpty) return;
    try {
      final saved = await SharedPreferences.getInstance();
      linkNotice.value = Uri.base.toString().contains('error')
          ? explainLink(Uri.base)
          : null;
      guest.value = saved.getBool(_guestKey) ?? false;
      await Supabase.initialize(url: url, publishableKey: key);
      use(_SupabaseBackend());
    } catch (e) {
      debugPrint('Accounts are unavailable: ${e.runtimeType}');
    }
  }

  static void use(AuthBackend? value) {
    _subscription?.cancel();
    backend = value;
    user.value = null;
    favourites.value = const {};
    _subscription = value?.users.listen((next) {
      if (next?.id == user.value?.id) return;
      favourites.value = const {};
      user.value = next;
      if (next != null) _loadFavourites(next);
    }, onError: (_) {
      // For example an expired link, or one opened in another browser.
      linkNotice.value = explainLink(Uri.base);
    });
  }

  static Future<void> _loadFavourites(AppUser owner) async {
    try {
      final slugs = await ApiService.getFavourites();
      if (user.value?.id == owner.id) favourites.value = slugs.toSet();
    } catch (_) {
      // Favourites are a convenience. The rest of the app works without them.
    }
  }

  static Future<void> continueAsGuest() async {
    guest.value = true;
    try {
      final saved = await SharedPreferences.getInstance();
      await saved.setBool(_guestKey, true);
    } catch (_) {
      // They will be asked again next time.
    }
  }

  /// Changes a favourite at once, and changes it back if saving fails.
  static Future<void> toggleFavourite(String slug) async {
    final on = !favourites.value.contains(slug);
    void set(bool value) => favourites.value = value
        ? {...favourites.value, slug}
        : favourites.value.difference({slug});
    set(on);
    try {
      await ApiService.setFavourite(slug, on);
    } catch (_) {
      set(!on);
      rethrow;
    }
  }
}

class _SupabaseBackend implements AuthBackend {
  GoTrueClient get _auth => Supabase.instance.client.auth;

  static AppUser? _user(Session? session) => session == null
      ? null
      : (id: session.user.id, email: session.user.email ?? '');

  @override
  Stream<AppUser?> get users =>
      _auth.onAuthStateChange.map((change) => _user(change.session));

  @override
  bool get hasGoogle => const bool.fromEnvironment('GOOGLE_SIGN_IN');

  @override
  Future<String?> token() async {
    final session = _auth.currentSession;
    if (session == null || !session.isExpired) return session?.accessToken;
    return (await _friendly(_auth.refreshSession)).session?.accessToken;
  }

  /// Turns Supabase errors into messages that can be shown.
  Future<T> _friendly<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AuthRetryableFetchException {
      throw ApiException('Could not reach the sign-in service. Please try again.');
    } on AuthException catch (e) {
      throw ApiException(e.message);
    }
  }

  @override
  Future<void> signIn(String email, String password) => _friendly(
      () => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<bool> signUp(String email, String password) async {
    final result = await _friendly(() => _auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: kIsWeb ? Uri.base.origin : null,
        ));
    return result.session != null;
  }

  @override
  Future<void> signInWithGoogle() => _friendly(() => _auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? Uri.base.origin : null,
      ));

  @override
  Future<void> signOut() => _friendly(() => _auth.signOut(scope: SignOutScope.local));
}
