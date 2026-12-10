import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../features/asistencias/asistencias_page.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/login_page.dart';
import '../features/matriculas/aperturas_page.dart';
import '../features/matriculas/matriculas_page.dart';
import '../features/oferta/oferta_page.dart';
import '../features/personas/personas_page.dart';
import '../features/portal/available_page.dart';
import '../features/portal/history_page.dart';
import '../features/portal/my_courses_page.dart';
import '../features/portal/profile_page.dart';
import '../features/portal/teacher_page.dart';
import '../features/resumen/resumen_page.dart';
import '../features/sedes/sedes_page.dart';
import '../features/shell/app_shell.dart';

/// Rutas del panel. `minLevel` es el nivel jerárquico mínimo del cargo
/// (ROLES_Y_PERMISOS.md): 1 Recepción · 2 Secretaría · 3 Coordinación · 4 Dirección.
class AppRoute {
  const AppRoute(this.path, this.label, this.minLevel);
  final String path;
  final String label;
  final int minLevel;

  static const asistencias = AppRoute('/asistencias', 'Asistencias', 1);
  static const matriculas = AppRoute('/matriculas', 'Matrículas', 2);
  static const personas = AppRoute('/personas', 'Personas', 1);
  static const aperturas = AppRoute('/aperturas', 'Apertura de cursos', 3);
  static const oferta = AppRoute('/oferta', 'Oferta académica', 4);
  static const sedes = AppRoute('/sedes', 'Sedes y aulas', 1);
  static const resumen = AppRoute('/resumen', 'Resumen y KPIs', 3);

  static const misClases = AppRoute('/mis-clases', 'Mis clases', 0);
  static const misCursos = AppRoute('/mis-cursos', 'Mis cursos', 0);
  static const hijos = AppRoute('/estudiantes', 'Mis estudiantes', 0);
  static const historial = AppRoute('/historial', 'Mis asistencias', 0);
  static const disponibles = AppRoute('/disponibles', 'Cursos disponibles', 0);
  static const perfil = AppRoute('/perfil', 'Mi cuenta', 0);

  static const staff = [
    asistencias,
    matriculas,
    personas,
    aperturas,
    oferta,
    sedes,
    resumen
  ];

  /// Menú que corresponde al perfil en uso.
  static List<AppRoute> forUser(AuthUser user) => switch (user.role) {
        UserRole.staff => [
            for (final r in staff)
              if (user.hasLevel(r.minLevel)) r,
            perfil,
          ],
        UserRole.teacher => const [asistencias, misClases, perfil],
        UserRole.student => const [misCursos, historial, disponibles, perfil],
        UserRole.guardian => const [hijos, disponibles, perfil],
      };

  static String homeFor(AuthUser user) => switch (user.role) {
        UserRole.staff => user.hasLevel(matriculas.minLevel)
            ? matriculas.path
            : asistencias.path,
        _ => forUser(user).first.path,
      };
}

/// Última página visitada. Al cambiar de tema se crea un GoRouter nuevo (para
/// que Flutter reconstruya todo desde cero) y este dato lo deja en la misma página.
String _lastLocation = '/login';

final routerProvider = Provider<GoRouter>((ref) {
  // Avisa al router cuando cambia la sesión sin reconstruirlo.
  final refresh = ValueNotifier<int>(0);
  ref.listen(authProvider, (_, _) => refresh.value++);
  // Sin onDispose: el GoRouter anterior sigue montado un instante tras
  // reemplazarlo por uno nuevo al cambiar de tema.

  String? guard(String location) {
    _lastLocation = location;
    final user = ref.read(authProvider).user;
    if (user == null) return location == '/login' ? null : '/login';
    if (location == '/login') return AppRoute.homeFor(user);
    if (!AppRoute.forUser(user).any((r) => r.path == location)) {
      return AppRoute.homeFor(user);
    }
    return null;
  }

  return GoRouter(
    initialLocation: _lastLocation,
    refreshListenable: refresh,
    redirect: (context, state) => guard(state.matchedLocation),
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      ShellRoute(
        builder: (_, state, child) =>
            AppShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
              path: AppRoute.asistencias.path,
              builder: (_, _) => const AsistenciasPage()),
          GoRoute(
              path: AppRoute.matriculas.path,
              builder: (_, _) => const MatriculasPage()),
          GoRoute(
              path: AppRoute.personas.path,
              builder: (_, _) => const PersonasPage()),
          GoRoute(
              path: AppRoute.aperturas.path,
              builder: (_, _) => const AperturasPage()),
          GoRoute(
              path: AppRoute.oferta.path,
              builder: (_, _) => const OfertaPage()),
          GoRoute(
              path: AppRoute.sedes.path,
              builder: (_, _) => const SedesPage()),
          GoRoute(
              path: AppRoute.misClases.path,
              builder: (_, _) => const TeacherCoursesPage()),
          GoRoute(
              path: AppRoute.misCursos.path,
              builder: (_, _) => const MyCoursesPage()),
          GoRoute(
              path: AppRoute.hijos.path,
              builder: (_, _) => const WardsPage()),
          GoRoute(
              path: AppRoute.historial.path,
              builder: (_, _) => const HistoryPage()),
          GoRoute(
              path: AppRoute.disponibles.path,
              builder: (_, _) => const AvailablePage()),
          GoRoute(
              path: AppRoute.perfil.path,
              builder: (_, _) => const ProfilePage()),
          GoRoute(
              path: AppRoute.resumen.path,
              builder: (_, _) => const ResumenPage()),
        ],
      ),
    ],
  );
});
