import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/courier_flow/outbox_sync_controller.dart' show databaseProvider;
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart' show deliveriesProvider;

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

  AuthNotifier(this._ref)
      : super(AuthState(
          isAuthenticated: false,
          userId: '',
          name: '',
          email: '',
          role: AppRole.customer,
          token: null,
        )) {
    if (kIsWeb && googleWebClientId.isNotEmpty) {
      _initGoogleSignInForWeb();
    }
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
      state = state.copyWith();
    }, onError: (_) {
      isGoogleWebInitialized = true;
      state = state.copyWith();
    });
  }

  String _extractError(Object e) {
    if (e is DioException && e.response?.data is Map) {
      final msg = e.response?.data['error'] as String?;
      if (msg != null && msg.isNotEmpty) return msg;
    }
    return 'Authentication failed. Please check your credentials and try again.';
  }

  Future<void> _clearSessionCaches() async {
    try {
      await _ref.read(databaseProvider).clearAllLocalData();
    } catch (e) {
      debugPrint('Drift cache clear warning: $e');
    }
    try {
      _ref.read(deliveriesProvider.notifier).clearOrders();
    } catch (_) {}
  }

  Future<bool> login(String email, String password, AppRole selectedRole) async {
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
      final returnedRoleStr = (response.data['role'] as String?) ?? roleStr;
      final returnedRole = returnedRoleStr.toUpperCase() == 'COURIER' ? AppRole.courier : AppRole.customer;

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

      state = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        name: response.data['name'] as String? ?? '',
        email: response.data['email'] as String? ?? email.trim().toLowerCase(),
        role: returnedRole,
        token: token,
        canSwitchToCourier: returnedRole == AppRole.courier,
        isLoading: false,
      );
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

      state = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        name: response.data['name'] as String? ?? '',
        email: response.data['email'] as String? ?? '',
        role: returnedRole,
        token: token,
        canSwitchToCourier: returnedRole == AppRole.courier,
        isLoading: false,
      );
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
        error: 'Google Sign-In is not configured (missing GOOGLE_WEB_CLIENT_ID).',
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
          error: 'Google Sign-In did not return an ID token. Verify GOOGLE_WEB_CLIENT_ID configuration.',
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

      state = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        name: response.data['name'] as String? ?? name.trim(),
        email: response.data['email'] as String? ?? email.trim().toLowerCase(),
        role: returnedRole,
        token: token,
        canSwitchToCourier: returnedRole == AppRole.courier,
        isLoading: false,
      );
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
      if (token == null || token.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Role switch failed');
        return false;
      }

      await _clearSessionCaches();
      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: roleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(newRole);

      state = state.copyWith(
        role: newRole,
        token: token,
        canSwitchToCourier: newRole == AppRole.courier ? true : state.canSwitchToCourier,
        isLoading: false,
      );
      return true;
    } catch (e) {
      final isForbidden = e is DioException && e.response?.statusCode == 403;
      state = state.copyWith(
        isLoading: false,
        canSwitchToCourier: (isForbidden && newRole == AppRole.courier) ? false : state.canSwitchToCourier,
        error: _extractError(e),
      );
      return false;
    }
  }

  Future<void> logout() async {
    await _clearSessionCaches();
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
    _googleUserSub?.cancel();
    super.dispose();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
