import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'secure_storage_service.g.dart';

/// Keys for values kept in secure storage.
abstract final class SecureKeys {
  /// Device token of a demo account. Real sessions live in [authSession].
  static const accessToken = 'auth.access_token';

  /// The Supabase session, owned by `SupabaseSessionSource`.
  static const authSession = 'auth.supabase_session';
  static const user = 'auth.user';
  static const consentHistory = 'consent.history';
  static const pendingConsents = 'consent.pending';
  static const appLockEnabled = 'security.app_lock';

  /// Chat history is stored per user: `chat.history.<userId>`.
  static String chatHistory(String userId) => 'chat.history.$userId';

  /// Gratitude jar entries, per user: `gratitude.jar.<userId>`.
  static String gratitudeJar(String userId) => 'gratitude.jar.$userId';

  /// Self-care checklist and history, per user: `self.care.<userId>`.
  static String selfCare(String userId) => 'self.care.$userId';

  /// Values that stay on logout: each user's gratitude jar and self-care
  /// checklist, so they are still there when the same account signs in
  /// again on this device. They are keyed by user id, so another account
  /// never sees them.
  static bool keptOnLogout(String key) =>
      key.startsWith('gratitude.jar.') || key.startsWith('self.care.');
}

/// Encrypted key-value storage for tokens and sensitive user data.
abstract interface class SecureStorageService {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);

  /// Removes every stored value except those whose key passes [keep].
  /// Used on logout.
  Future<void> deleteAll({bool Function(String key)? keep});
}

/// [SecureStorageService] backed by `flutter_secure_storage`.
class FlutterSecureStorageService implements SecureStorageService {
  const new([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll({bool Function(String key)? keep}) async {
    if (keep == null) {
      await _storage.deleteAll();
      return;
    }
    final keys = (await _storage.readAll()).keys;
    for (final key in keys) {
      if (!keep(key)) await _storage.delete(key: key);
    }
  }
}

@Riverpod(keepAlive: true)
SecureStorageService secureStorage(Ref ref) =>
    const FlutterSecureStorageService();
