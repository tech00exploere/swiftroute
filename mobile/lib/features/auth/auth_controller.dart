import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/network/dio_client.dart';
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
          isAuthenticated: true, // Default authenticated for demo ease
          userId: '650123456789012345678901',
          email: 'priyanshu@swiftroute.app',
          role: AppRole.customer,
          token: DioClient.devBearerToken,
        ));

  Future<bool> login(String email, String password, AppRole selectedRole) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dio = _ref.read(dioClientProvider).dio;
      final roleStr = selectedRole == AppRole.customer ? 'CUSTOMER' : 'COURIER';

      final response = await dio.post('/auth/login', data: {
        "user_id": selectedRole == AppRole.customer ? "650123456789012345678901" : "650999999999999999999999",
        "role": roleStr,
      });

      final token = response.data['access_token'] as String?;

      _ref.read(roleProvider.notifier).setRole(selectedRole);

      state = state.copyWith(
        isAuthenticated: true,
        userId: selectedRole == AppRole.customer ? "650123456789012345678901" : "650999999999999999999999",
        email: email,
        role: selectedRole,
        token: token ?? DioClient.devBearerToken,
        isLoading: false,
      );
      return true;
    } catch (e) {
      // Fallback dev login
      _ref.read(roleProvider.notifier).setRole(selectedRole);
      state = state.copyWith(
        isAuthenticated: true,
        userId: selectedRole == AppRole.customer ? "650123456789012345678901" : "650999999999999999999999",
        email: email,
        role: selectedRole,
        token: DioClient.devBearerToken,
        isLoading: false,
      );
      return true;
    }
  }

  void logout() {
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
