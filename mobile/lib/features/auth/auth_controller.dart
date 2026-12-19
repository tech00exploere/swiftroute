import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:swiftroute/core/auth/session_storage.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/courier_flow/outbox_sync_controller.dart' show databaseProvider;

class AuthState {
  final bool isAuthenticated;
  final String userId;
  final String name;
  final String email;
  final AppRole role;
  final String? token;
  final bool canSwitchToCourier;
  final bool isLoading;
  final String? error;

  AuthState({
    required this.isAuthenticated,
    required this.userId,
    this.name = '',
    required this.email,
    required this.role,
    this.token,
    this.canSwitchToCourier = true,
    this.isLoading = false,
    this.error,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    String? userId,
    String? name,
    String? email,
    AppRole? role,
    String? token,
    bool? canSwitchToCourier,
    bool? isLoading,
    String? error,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      token: token ?? this.token,
      canSwitchToCourier: canSwitchToCourier ?? this.canSwitchToCourier,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final Ref _ref;
  GoogleSignIn? _googleSignIn;
  StreamSubscription<GoogleSignInAccount?>? _googleUserSub;

  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  static bool isGoogleWebInitialized = false;

  AuthNotifier(this._ref) : super(_loadInitialState()) {
    DioClient().onUnauthorized = _handleUnauthorizedSessionExpiry;

    if (state.isAuthenticated && state.token != null && state.token!.isNotEmpty) {
      final restored = state;
      DioClient().setAuthToken(restored.token);
      final roleStr = restored.role == AppRole.courier ? 'COURIER' : 'CUSTOMER';
      WebSocketManager().connect(userId: restored.userId, role: roleStr, token: restored.token);
      Future.microtask(() {
        if (mounted) {
          _ref.read(roleProvider.notifier).setRole(restored.role);
        }
      });
    }

    if (kIsWeb && googleWebClientId.isNotEmpty) {
      _initGoogleSignInForWeb();
    }
  }

  static bool _isJwtExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map && payload['exp'] is num) {
        final expMillis = (payload['exp'] as num).toInt() * 1000;
        // Treat tokens within 30s of expiry as expired
        return DateTime.now().millisecondsSinceEpoch >= (expMillis - 30000);
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static AuthState _loadInitialState() {
    final empty = AuthState(
      isAuthenticated: false,
      userId: '',
      name: '',
      email: '',
      role: AppRole.customer,
      token: null,
    );

    final raw = readPersistedSessionJson();
    if (raw == null || raw.isEmpty) return empty;

    try {
      final data = jsonDecode(raw);
      if (data is! Map) return empty;
      final token = (data['token'] as String?) ?? '';
      final userId = (data['userId'] as String?) ?? '';
      if (token.isEmpty || userId.isEmpty || _isJwtExpired(token)) {
        clearPersistedSessionJson();
        return empty;
      }
      final roleStr = ((data['role'] as String?) ?? 'CUSTOMER').toUpperCase();
      final role = roleStr == 'COURIER' ? AppRole.courier : AppRole.customer;
      final canSwitch = (data['canSwitchToCourier'] as bool?) ?? true;

      return AuthState(
        isAuthenticated: true,
        userId: userId,
        name: (data['name'] as String?) ?? '',
        email: (data['email'] as String?) ?? '',
        role: role,
        token: token,
        canSwitchToCourier: canSwitch,
      );
    } catch (_) {
      clearPersistedSessionJson();
      return empty;
    }
  }

  void _persistSession(AuthState s) {
    if (!s.isAuthenticated || s.token == null || s.token!.isEmpty || s.userId.isEmpty) {
      clearPersistedSessionJson();
      return;
    }
    writePersistedSessionJson(jsonEncode({
      'userId': s.userId,
      'name': s.name,
      'email': s.email,
      'role': s.role == AppRole.courier ? 'COURIER' : 'CUSTOMER',
      'token': s.token,
      'canSwitchToCourier': s.canSwitchToCourier,
    }));
  }

  void _handleUnauthorizedSessionExpiry() {
    if (!mounted || !state.isAuthenticated) return;
    clearPersistedSessionJson();
    DioClient().setAuthToken(null);
    WebSocketManager().disconnect();
    _ref.read(roleProvider.notifier).setRole(AppRole.customer);
    state = AuthState(
      isAuthenticated: false,
      userId: '',
      name: '',
      email: '',
      role: AppRole.customer,
      token: null,
      canSwitchToCourier: true,
      isLoading: false,
      error: 'Your session expired. Please sign in again.',
    );
  }

  GoogleSignIn _getGoogleSignIn() {
    if (_googleSignIn != null) return _googleSignIn!;
    _googleSignIn = kIsWeb
        ? GoogleSignIn(
            clientId: googleWebClientId.isNotEmpty ? googleWebClientId : null,
            scopes: const ['email', 'profile'],
          )
        : GoogleSignIn(
            serverClientId: googleWebClientId.isNotEmpty ? googleWebClientId : null,
            scopes: const ['email', 'profile'],
          );
    return _googleSignIn!;
  }

  void _initGoogleSignInForWeb() {
    final gsi = _getGoogleSignIn();
    _googleUserSub?.cancel();
    _googleUserSub = gsi.onCurrentUserChanged.listen((account) async {
      if (account == null || state.isAuthenticated) return;
      try {
        final auth = await account.authentication;
        final idToken = auth.idToken;
        if (idToken != null && idToken.isNotEmpty) {
          await exchangeGoogleIdToken(idToken);
        }
      } catch (e) {
        debugPrint('Web Google Sign-In event error: $e');
      }
    });
    // Trigger GoogleSignInPlugin::initWithParams() on web before web.renderButton() is called.
    gsi.signInSilently(suppressErrors: true).then<void>((_) {
      isGoogleWebInitialized = true;
      if (mounted) state = state.copyWith();
    }, onError: (_) {
      isGoogleWebInitialized = true;
      if (mounted) state = state.copyWith();
    });
  }

  String _extractError(Object e) {
    if (e is DioException) {
      if (e.response?.data is Map) {
        final msg = e.response?.data['error'] as String?;
        if (msg != null && msg.isNotEmpty) return msg;
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.connectionError) {
        return 'Server is waking up or unreachable. Please wait a few seconds and try again.';
      }
      final code = e.response?.statusCode;
      if (code == 502 || code == 503 || code == 504) {
        return 'SwiftRoute server is starting up. Please tap again in a few seconds.';
      }
      if (code == 403) {
        return 'Your account is not authorized for the selected role.';
      }
      if (code == 409) {
        return 'An account with this email already exists. Try signing in instead.';
      }
    }
    if (e is PlatformException) {
      if (e.code == 'sign_in_canceled') {
        return 'Google Sign-In was cancelled.';
      }
      return 'Google Sign-In failed on this device (${e.code}). Verify Android SHA-1 & GOOGLE_WEB_CLIENT_ID, or sign in with Email & Password.';
    }
    return 'Authentication failed. Please check your credentials and try again.';
  }

  Future<void> _clearSessionCaches() async {
    try {
      await _ref.read(databaseProvider).clearAllLocalData();
    } catch (e) {
      debugPrint('Drift cache clear warning: $e');
    }
  }

  bool _resolveCanSwitchToCourier(dynamic responseData, AppRole returnedRole) {
    if (returnedRole == AppRole.courier) return true;
    if (responseData is Map && responseData['can_switch_to_courier'] is bool) {
      return responseData['can_switch_to_courier'] as bool;
    }
    // Keep enabled until server explicitly rejects with 403 or can_switch_to_courier: false
    return true;
  }

  Future<bool> login(String email, String password, AppRole selectedRole) async {
    if (email.trim().isEmpty || password.isEmpty) {
      state = state.copyWith(isLoading: false, error: 'Please enter your email and password.');
      return false;
    }
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dio = _ref.read(dioClientProvider).dio;
      final roleStr = selectedRole == AppRole.customer ? 'CUSTOMER' : 'COURIER';

      final response = await dio.post('/auth/login', data: {
        "email": email.trim().toLowerCase(),
        "password": password,
        "role": roleStr,
      });

      final token = response.data['access_token'] as String?;
      final userId = response.data['user_id'] as String? ?? '';
      final returnedRoleStr = ((response.data['role'] as String?) ?? roleStr).toUpperCase();
      final returnedRole = returnedRoleStr == 'COURIER' ? AppRole.courier : AppRole.customer;

      if (token == null || token.isEmpty || userId.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Authentication failed: invalid server response');
        return false;
      }

      if (state.userId.isNotEmpty && state.userId != userId) {
        await _clearSessionCaches();
      }

      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: returnedRoleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(returnedRole);

      final nextState = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        name: response.data['name'] as String? ?? '',
        email: response.data['email'] as String? ?? email.trim().toLowerCase(),
        role: returnedRole,
        token: token,
        canSwitchToCourier: _resolveCanSwitchToCourier(response.data, returnedRole),
        isLoading: false,
        error: null,
      );
      state = nextState;
      _persistSession(nextState);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e),
      );
      return false;
    }
  }

  /// Exchanges a verified Google ID token with POST /api/v1/auth/google and routes strictly by server role.
  Future<bool> exchangeGoogleIdToken(String idToken) async {
    if (idToken.trim().isEmpty) {
      state = state.copyWith(
        isLoading: false,
        error: 'Google Sign-In did not return an ID token. Verify GOOGLE_WEB_CLIENT_ID configuration.',
      );
      return false;
    }
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dio = _ref.read(dioClientProvider).dio;
      final response = await dio.post('/auth/google', data: {
        "id_token": idToken,
      });

      final token = response.data['access_token'] as String?;
      final userId = response.data['user_id'] as String? ?? '';
      final roleStr = ((response.data['role'] as String?) ?? 'CUSTOMER').toUpperCase();
      final returnedRole = roleStr == 'COURIER' ? AppRole.courier : AppRole.customer;

      if (token == null || token.isEmpty || userId.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          error: 'Google authentication failed: invalid server response',
        );
        return false;
      }

      if (state.userId.isNotEmpty && state.userId != userId) {
        await _clearSessionCaches();
      }

      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: roleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(returnedRole);

      final nextState = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        name: response.data['name'] as String? ?? '',
        email: response.data['email'] as String? ?? '',
        role: returnedRole,
        token: token,
        canSwitchToCourier: _resolveCanSwitchToCourier(response.data, returnedRole),
        isLoading: false,
        error: null,
      );
      state = nextState;
      _persistSession(nextState);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e),
      );
      return false;
    }
  }

  Future<bool> loginWithGoogle(AppRole selectedRole, {String? idTokenOverride}) async {
    if (idTokenOverride != null && idTokenOverride.isNotEmpty) {
      return exchangeGoogleIdToken(idTokenOverride);
    }

    if (googleWebClientId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        error: 'Google Sign-In requires GOOGLE_WEB_CLIENT_ID. Please sign in with Email & Password or pass --dart-define=GOOGLE_WEB_CLIENT_ID=...',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, error: null);
    try {
      final gsi = _getGoogleSignIn();
      final account = await gsi.signIn();
      if (account == null) {
        state = state.copyWith(
          isLoading: false,
          error: 'Google Sign-In was cancelled.',
        );
        return false;
      }
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          error: 'Google Sign-In did not return an ID token. Verify Android SHA-1 & GOOGLE_WEB_CLIENT_ID configuration.',
        );
        return false;
      }
      return exchangeGoogleIdToken(idToken);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e),
      );
      return false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required AppRole selectedRole,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dio = _ref.read(dioClientProvider).dio;
      final roleStr = selectedRole == AppRole.customer ? 'CUSTOMER' : 'COURIER';

      final response = await dio.post('/auth/register', data: {
        "name": name.trim(),
        "email": email.trim().toLowerCase(),
        "phone": phone.trim(),
        "password": password,
        "role": roleStr,
      });

      final token = response.data['access_token'] as String?;
      final userId = response.data['user_id'] as String? ?? '';
      final returnedRoleStr = ((response.data['role'] as String?) ?? roleStr).toUpperCase();
      final returnedRole = returnedRoleStr == 'COURIER' ? AppRole.courier : AppRole.customer;

      if (token == null || token.isEmpty || userId.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Registration failed: invalid server response');
        return false;
      }

      await _clearSessionCaches();
      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: returnedRoleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(returnedRole);

      final nextState = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        name: response.data['name'] as String? ?? name.trim(),
        email: response.data['email'] as String? ?? email.trim().toLowerCase(),
        role: returnedRole,
        token: token,
        canSwitchToCourier: _resolveCanSwitchToCourier(response.data, returnedRole),
        isLoading: false,
        error: null,
      );
      state = nextState;
      _persistSession(nextState);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _extractError(e),
      );
      return false;
    }
  }

  Future<bool> switchRole(AppRole newRole) async {
    if (!state.isAuthenticated) return false;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dio = _ref.read(dioClientProvider).dio;
      final roleStr = newRole == AppRole.customer ? 'CUSTOMER' : 'COURIER';
      final response = await dio.post('/auth/switch-role', data: {'role': roleStr});

      final token = response.data['access_token'] as String?;
      final userId = response.data['user_id'] as String? ?? state.userId;
      final returnedRoleStr = ((response.data['role'] as String?) ?? roleStr).toUpperCase();
      final resolvedRole = returnedRoleStr == 'COURIER' ? AppRole.courier : AppRole.customer;
      if (token == null || token.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Role switch failed');
        return false;
      }

      await _clearSessionCaches();
      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: returnedRoleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(resolvedRole);

      final nextState = state.copyWith(
        role: resolvedRole,
        token: token,
        canSwitchToCourier: _resolveCanSwitchToCourier(response.data, resolvedRole),
        isLoading: false,
        error: null,
      );
      state = nextState;
      _persistSession(nextState);
      return true;
    } catch (e) {
      final isForbidden = e is DioException && e.response?.statusCode == 403;
      final nextState = state.copyWith(
        isLoading: false,
        canSwitchToCourier: (isForbidden && newRole == AppRole.courier) ? false : state.canSwitchToCourier,
        error: _extractError(e),
      );
      state = nextState;
      _persistSession(nextState);
      return false;
    }
  }

  Future<void> logout() async {
    await _clearSessionCaches();
    clearPersistedSessionJson();
    DioClient().setAuthToken(null);
    WebSocketManager().disconnect();
    try {
      await _googleSignIn?.signOut();
    } catch (_) {}
    _ref.read(roleProvider.notifier).setRole(AppRole.customer);
    state = AuthState(
      isAuthenticated: false,
      userId: '',
      name: '',
      email: '',
      role: AppRole.customer,
      token: null,
      canSwitchToCourier: true,
      isLoading: false,
    );
  }

  @override
  void dispose() {
    if (DioClient().onUnauthorized == _handleUnauthorizedSessionExpiry) {
      DioClient().onUnauthorized = null;
    }
    _googleUserSub?.cancel();
    super.dispose();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
