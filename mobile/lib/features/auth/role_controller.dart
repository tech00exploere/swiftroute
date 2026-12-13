import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppRole { customer, courier }

class RoleNotifier extends StateNotifier<AppRole> {
  RoleNotifier() : super(AppRole.customer);

  void toggleRole() {
    state = state == AppRole.customer ? AppRole.courier : AppRole.customer;
  }

  void setRole(AppRole role) {
    state = role;
  }
}

final roleProvider = StateNotifierProvider<RoleNotifier, AppRole>((ref) {
  return RoleNotifier();
});
