import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repositories.dart';

class AuthState {
  const AuthState({this.user, this.loading = false, this.error});
  final AuthUser? user;
  final bool loading;
  final String? error;

  bool get isLoggedIn => user != null;
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final backend = ref.watch(backendProvider);
    if (backend is ApiRepository) {
      backend.onSessionExpired = () {
        _forgetData();
        state = const AuthState(error: 'Tu sesión terminó. Vuelve a ingresar.');
      };
    }
    return const AuthState();
  }

  /// Recupera la sesión guardada al abrir la app.
  Future<void> restore() async {
    state = const AuthState(loading: true);
    AuthUser? user;
    try {
      user = await ref.read(authRepositoryProvider).restore();
    } catch (_) {}
    state = AuthState(user: user);
  }

  void switchRole(UserRole role) {
    final user = state.user;
    if (user != null) state = AuthState(user: user.withRole(role));
  }

  /// Los datos de una cuenta no deben verse al entrar con otra.
  void _forgetData() {
    for (final p in sessionDataProviders) {
      ref.invalidate(p);
    }
  }

  Future<void> login(String login, String password) async {
    state = const AuthState(loading: true);
    try {
      final user =
          await ref.read(authRepositoryProvider).login(login, password);
      state = AuthState(user: user);
    } on AuthException catch (e) {
      state = AuthState(error: e.message);
    } catch (_) {
      state = const AuthState(
          error: 'No se pudo iniciar sesión. Intenta nuevamente.');
    }
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    _forgetData();
    state = const AuthState();
  }
}

final authProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
