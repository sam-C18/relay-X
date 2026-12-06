import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

abstract interface class InstallationIdentityStore {
  Future<String?> readOriginId();
  Future<void> writeOriginId(String value);
}

/// Stores the installation identity in the app's private preferences store.
class SharedPreferencesInstallationIdentityStore
    implements InstallationIdentityStore {
  SharedPreferencesInstallationIdentityStore({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const _originIdKey = 'relayx.installation.origin_id.v1';

  final Future<SharedPreferences> Function() _preferencesLoader;

  @override
  Future<String?> readOriginId() async {
    final preferences = await _preferencesLoader();
    return preferences.getString(_originIdKey);
  }

  @override
  Future<void> writeOriginId(String value) async {
    final preferences = await _preferencesLoader();
    if (!await preferences.setString(_originIdKey, value)) {
      throw StateError('Could not persist the installation identity');
    }
  }
}

/// Provides one opaque UUID v4 for this app installation.
///
/// The identity is intentionally independent of device information and radio
/// identifiers. Recreating this provider reuses the value from its store.
class InstallationIdentityProvider {
  InstallationIdentityProvider({
    required InstallationIdentityStore store,
    Uuid uuid = const Uuid(),
  })  : _store = store,
        _uuid = uuid;

  static final _uuidV4Pattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-4[0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  final InstallationIdentityStore _store;
  final Uuid _uuid;
  Future<String>? _originIdFuture;

  Future<String> getOriginId() {
    final pending = _originIdFuture;
    if (pending != null) return pending;

    final load = _loadOrCreate();
    _originIdFuture = load;
    return load.catchError((Object error, StackTrace stackTrace) {
      if (identical(_originIdFuture, load)) _originIdFuture = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<String> _loadOrCreate() async {
    final stored = await _store.readOriginId();
    if (stored != null && _uuidV4Pattern.hasMatch(stored)) return stored;

    final generated = _uuid.v4();
    await _store.writeOriginId(generated);
    return generated;
  }
}
