import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_repository.dart';
import 'mock_repository.dart';
import 'people.dart';
import 'portal.dart';
import 'token_store.dart';
import 'models.dart';
import 'repositories.dart';

/// Único punto donde se decide el origen de los datos. Por defecto, el servidor
/// del instituto. Con `--dart-define=API_URL=http://host:puerto` se usa otro y
/// con `--dart-define=API_URL=demo`, los datos de demostración.
const apiUrl = String.fromEnvironment('API_URL',
    defaultValue: 'https://iisep.kodice.net.pe');
const isDemo = apiUrl == 'demo';

/// Un solo objeto para todos los contratos (comparten la sesión).
final backendProvider = Provider<Object>((_) =>
    isDemo ? MockRepository() : ApiRepository(apiUrl, tokens: SecureTokenStore()));
T _as<T>(Ref ref) => ref.watch(backendProvider) as T;

final authRepositoryProvider =
    Provider<AuthRepository>((ref) => _as(ref));
final academicRepositoryProvider =
    Provider<AcademicRepository>((ref) => _as(ref));

final branchesProvider = FutureProvider<List<Branch>>(
    (ref) => ref.watch(academicRepositoryProvider).branches());
final careersProvider = FutureProvider<List<Career>>(
    (ref) => ref.watch(academicRepositoryProvider).careers());
final modulesProvider = FutureProvider<List<Module>>(
    (ref) => ref.watch(academicRepositoryProvider).modules());
final coursesProvider = FutureProvider<List<Course>>(
    (ref) => ref.watch(academicRepositoryProvider).courses());
final scheduledCoursesProvider = FutureProvider<List<ScheduledCourse>>(
    (ref) => ref.watch(academicRepositoryProvider).scheduledCourses());
final enrollmentsProvider = FutureProvider<List<Enrollment>>(
    (ref) => ref.watch(academicRepositoryProvider).enrollments());

final infrastructureRepositoryProvider = Provider<InfrastructureRepository>(
    (ref) => _as(ref));
final inactiveBranchesProvider = FutureProvider<List<Branch>>(
    (ref) => ref.watch(infrastructureRepositoryProvider).inactiveBranches());
final classroomSchedulesProvider =
    FutureProvider.autoDispose.family<List<ClassroomSchedule>, int>((ref, id) =>
        ref.watch(infrastructureRepositoryProvider).classroomSchedules(id));

final enrollmentRepositoryProvider =
    Provider<EnrollmentRepository>((ref) => _as(ref));

final scheduleRepositoryProvider =
    Provider<ScheduleRepository>((ref) => _as(ref));
final teachersProvider = FutureProvider<List<Teacher>>(
    (ref) => ref.watch(scheduleRepositoryProvider).teachers());

final catalogRepositoryProvider =
    Provider<CatalogRepository>((ref) => _as(ref));

final portalRepositoryProvider =
    Provider<PortalRepository>((ref) => _as(ref));

final peopleRepositoryProvider =
    Provider<PeopleRepository>((ref) => _as(ref));

/// Todo lo que depende de quién ingresó; se descarta al cerrar sesión.
final sessionDataProviders = [
  branchesProvider,
  careersProvider,
  modulesProvider,
  coursesProvider,
  scheduledCoursesProvider,
  enrollmentsProvider,
  inactiveBranchesProvider,
  teachersProvider,
];
