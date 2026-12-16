import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

final dioClientProvider = Provider((ref) => DioClient());

class AuthState {
  final bool isAuthenticated;
  final String userId;
  final String email;
  final AppRole role;
  final String? token;
  final bool isLoading;
  final String? error;

  AuthState({
    required this.isAuthenticated,
    required this.userId,
    required this.email,
    required this.role,
    this.token,
    this.isLoading = false,
    this.error,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    String? userId,
    String? email,
    AppRole? role,
    String? token,
    bool? isLoading,
    String? error,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      role: role ?? this.role,
      token: token ?? this.token,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final Ref _ref;

  AuthNotifier(this._ref)
      : super(AuthState(
          isAuthenticated: false,
          userId: '',
          email: '',
          role: AppRole.customer,
          token: null,
        ));

  String _extractError(Object e) {
    if (e is DioException && e.response?.data is Map) {
      final msg = e.response?.data['error'] as String?;
      if (msg != null && msg.isNotEmpty) return msg;
    }
    return 'Authentication failed. Please check your credentials and try again.';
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
      if (token == null || token.isEmpty || userId.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Authentication failed: invalid server response');
        return false;
      }

      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: roleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(selectedRole);

      state = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        email: response.data['email'] as String? ?? email.trim().toLowerCase(),
        role: selectedRole,
        token: token,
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
      if (token == null || token.isEmpty || userId.isEmpty) {
        state = state.copyWith(isLoading: false, error: 'Registration failed: invalid server response');
        return false;
      }

      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: roleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(selectedRole);

      state = state.copyWith(
        isAuthenticated: true,
        userId: userId,
        email: response.data['email'] as String? ?? email.trim().toLowerCase(),
        role: selectedRole,
        token: token,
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

      DioClient().setAuthToken(token);
      WebSocketManager().connect(userId: userId, role: roleStr, token: token);
      _ref.read(roleProvider.notifier).setRole(newRole);

      state = state.copyWith(
        role: newRole,
        token: token,
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _extractError(e));
      return false;
    }
  }

  void logout() {
    DioClient().setAuthToken(null);
    WebSocketManager().disconnect();
    state = AuthState(
      isAuthenticated: false,
      userId: '',
      email: '',
      role: AppRole.customer,
      token: null,
      isLoading: false,
    );
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
