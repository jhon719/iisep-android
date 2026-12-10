import 'package:dio/dio.dart';

import 'models.dart';
import 'people.dart';
import 'portal.dart';
import 'repositories.dart';
import 'token_store.dart';

/// Implementación HTTP contra el backend Laravel (`/api/*`).
///
/// Autenticación: token Sanctum. Al ingresar se envía `device_name` y el
/// servidor devuelve un token que viaja en `Authorization: Bearer`.
class ApiRepository
    implements
        AuthRepository,
        AcademicRepository,
        InfrastructureRepository,
        EnrollmentRepository,
        ScheduleRepository,
        CatalogRepository,
        PortalRepository,
        PeopleRepository {
  ApiRepository(String baseUrl, {Dio? dio, TokenStore? tokens})
      : _dio = dio ?? Dio(),
        _tokens = tokens ?? MemoryTokenStore() {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    _dio.options
      ..baseUrl = '$base/api'
      ..headers = {'Accept': 'application/json'}
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      ..validateStatus = (_) => true; // los errores se traducen a mano
  }

  final Dio _dio;
  final TokenStore _tokens;
  String? _token;

  /// Se llama cuando el servidor rechaza el token (caducado o revocado).
  void Function()? onSessionExpired;

  // Claves de error que los formularios saben pintar junto a un campo.
  static const _formFields = {
    'address', 'branch_id', 'capacity', 'classroom_id', 'code', 'course_id',
    'days', 'name', 'phone', 'student_document', 'teacher_id', 'module_id',
  };

  // ── Transporte ──────────────────────────────────────────────────────────
  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    Set<String> formFields = const {},
    bool rule = false, // 422 = regla de negocio (sin formulario)
  }) async {
    final token = _token;
    final Response<dynamic> r;
    try {
      r = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          headers: token == null ? null : {'Authorization': 'Bearer $token'},
        ),
      );
    } on DioException {
      throw const BusinessRuleException(
          'No se pudo conectar con el servidor. Revisa tu internet.');
    }
    final code = r.statusCode ?? 0;
    final data = r.data;
    if (code >= 200 && code < 300) return data;

    final message = data is Map && data['message'] is String
        ? data['message'] as String
        : 'Error $code del servidor.';
    if (code == 403) throw ForbiddenException(message);
    if (code == 401) {
      if (_token != null) {
        _token = null;
        await _tokens.clear();
        onSessionExpired?.call();
      }
      throw const AuthException('Tu sesión terminó. Vuelve a ingresar.');
    }
    if (code == 422 && data is Map && data['errors'] is Map) {
      final errs = <String, String>{};
      (data['errors'] as Map).forEach((k, v) {
        errs['$k'] = v is List && v.isNotEmpty ? '${v.first}' : '$v';
      });
      final allKnown = !rule && errs.keys.every((k) => (_formFields.contains(k) || formFields.contains(k)));
      if (allKnown) throw ValidationException(errs);
      throw BusinessRuleException(errs.values.join(' '));
    }
    throw BusinessRuleException(message);
  }

  Future<List<Map<String, dynamic>>> _list(String path, {Map<String, dynamic>? query}) async {
    final d = await _send('GET', path, query: query);
    final rows = d is Map ? d['data'] : d;
    return (rows as List).cast<Map<String, dynamic>>();
  }

  static String _s(Object? v) => v == null ? '' : '$v';
  static int _i(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
  static DateTime _d(Object? v) => DateTime.parse('$v');

  static const _dayLabel = {
    'lunes': 'Lunes', 'martes': 'Martes', 'miercoles': 'Miércoles',
    'jueves': 'Jueves', 'viernes': 'Viernes', 'sabado': 'Sábado', 'domingo': 'Domingo',
  };
  static String _dayKey(String label) => label
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('á', 'a');
  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ── Auth ────────────────────────────────────────────────────────────────
  @override
  Future<AuthUser> login(String login, String password) async {
    _token = null;
    final Map d;
    try {
      d = await _send('POST', '/auth/login', body: {
        'login': login.trim(),
        'password': password,
        'device_name': 'app-android',
      }) as Map;
    } on ValidationException catch (e) {
      throw AuthException(e.fields.values.first);
    } on BusinessRuleException catch (e) {
      throw AuthException(e.message);
    }
    final token = d['token'];
    if (token is! String) {
      throw const AuthException(
          'El servidor no entregó el acceso. Intenta más tarde.');
    }
    _token = token;
    final user = parseUser(d['user'] as Map);
    if (user == null) {
      await logout();
      throw const AuthException(
          'Tu cuenta no tiene un perfil habilitado en la app.');
    }
    await _tokens.write(token);
    return user;
  }

  @override
  Future<AuthUser?> restore() async {
    _token = await _tokens.read();
    if (_token == null) return null;
    try {
      final d = await _send('GET', '/perfil') as Map;
      return parseUser((d['data'] ?? d['user'] ?? d) as Map);
    } catch (_) {
      return null; // sin red o token vencido: se pide ingresar
    }
  }

  static AuthUser? parseUser(Map u) {
    final names =
        (u['roles'] as List?)?.map((e) => '$e').toSet() ?? const <String>{};
    final roles = [
      for (final r in UserRole.values)
        if (names.contains(r.name)) r
    ];
    if (roles.isEmpty) return null;
    // Un apoderado figura además como estudiante: se entra como apoderado.
    final initial =
        roles.first == UserRole.student && roles.contains(UserRole.guardian)
            ? UserRole.guardian
            : roles.first;
    final staff = u['staff'] is Map ? u['staff'] as Map : null;
    return AuthUser(
      id: _i(u['id']),
      fullName: _s(u['full_name']),
      username: _s(u['username']),
      position: StaffPosition.parse(_s(staff?['position'])),
      branchId: staff?['branch_id'] == null ? null : _i(staff!['branch_id']),
      branchName: staff?['branch_name'] as String?,
      roles: roles,
      role: initial,
    );
  }

  @override
  Future<void> logout() async {
    if (_token != null) {
      try {
        await _send('POST', '/auth/logout');
      } catch (_) {}
    }
    _token = null;
    await _tokens.clear();
  }

  // ── Lectura ─────────────────────────────────────────────────────────────
  @override
  Future<List<Branch>> branches() async {
    final results = await Future.wait([_list('/admin/sedes'), _list('/admin/aulas')]);
    final rooms = <int, List<Classroom>>{};
    for (final a in results[1]) {
      rooms.putIfAbsent(_i(a['branch_id']), () => []).add(Classroom(
            id: _i(a['id']),
            branchId: _i(a['branch_id']),
            name: _s(a['name']),
            capacity: _i(a['capacity']),
          ));
    }
    return results[0].map((b) => _branch(b, rooms[_i(b['id'])] ?? const [])).toList();
  }

  Branch _branch(Map<String, dynamic> b, List<Classroom> rooms) => Branch(
        id: _i(b['id']),
        name: _s(b['name']),
        code: _s(b['code']),
        address: _s(b['address']),
        phone: _s(b['phone']),
        classrooms: rooms,
      );

  @override
  Future<List<Branch>> inactiveBranches() async {
    final rows = await _list('/admin/sedes', query: {'include_inactive': 1});
    return rows
        .where((b) => b['deleted_at'] != null || b['is_active'] == false)
        .map((b) => _branch(b, const []))
        .toList();
  }

  @override
  Future<List<Career>> careers() async => (await _list('/admin/carreras')).map((c) {
        final mods = ((c['modules'] as List?) ?? const []).cast<Map<String, dynamic>>().toList()
          ..sort((a, b) => _i(a['order']).compareTo(_i(b['order'])));
        final brs = ((c['branches'] as List?) ?? const []).cast<Map<String, dynamic>>();
        return Career(
          id: _i(c['id']),
          name: _s(c['name']),
          description: _s(c['description']),
          durationInWeeks: _i(c['duration_in_weeks']),
          moduleNames: [for (final m in mods) _s(m['name'])],
          moduleIds: [for (final m in mods) _i(m['id'])],
          branchNames: [for (final b in brs) _s(b['name'])],
          branchIds: [
            for (final id in (c['available_branch_ids'] as List?) ?? [for (final b in brs) b['id']])
              _i(id)
          ],
        );
      }).toList();

  @override
  Future<List<Module>> modules() async => (await _list('/admin/modulos')).map((m) {
        final cs = ((m['courses'] as List?) ?? const []).cast<Map<String, dynamic>>();
        return Module(
          id: _i(m['id']),
          name: _s(m['name']),
          description: _s(m['description']),
          durationInWeeks: _i(m['duration_in_weeks']),
          courseNames: [for (final c in cs) _s(c['name'])],
          courseIds: [for (final c in cs) _i(c['id'])],
        );
      }).toList();

  @override
  Future<List<Course>> courses() async => (await _list('/admin/talleres'))
      .map((c) => Course(
            id: _i(c['id']),
            name: _s(c['name']),
            description: _s(c['description']),
            durationInWeeks: _i(c['duration_in_weeks']),
            isWorkshop: c['is_workshop'] == true,
            moduleId: c['module_id'] == null ? null : _i(c['module_id']),
            moduleName: c['module_name'] as String?,
          ))
      .toList();

  @override
  Future<List<ScheduledCourse>> scheduledCourses() async =>
      (await _list('/admin/cursos-aperturados')).map((s) {
        final sch = ((s['schedules'] as List?) ?? const []).cast<Map<String, dynamic>>();
        final first = sch.isEmpty ? const <String, dynamic>{} : sch.first;
        return ScheduledCourse(
          id: _i(s['id']),
          courseId: _i(s['course_id']),
          branchId: _i(s['branch_id']),
          classroomId: _i(s['classroom_id']),
          teacherId: s['teacher_id'] == null ? null : _i(s['teacher_id']),
          courseName: _s(s['course_name']),
          isWorkshop: s['is_workshop'] == true,
          branchName: _s(s['branch_name']),
          classroomName: _s(s['classroom_name']),
          teacherName: s['teacher_name'] as String?,
          startDate: _d(s['start_date']),
          endDate: _d(s['end_date']),
          days: [
            for (final x in sch)
              _dayLabel[_s(x['day_of_week'])] ?? _s(x['day_label'])
          ],
          startTime: _s(first['start_time']),
          endTime: _s(first['end_time']),
          capacity: _i(s['capacity']),
          enrolled: _i(s['active_enrollments_count']),
        );
      }).toList();

  @override
  Future<List<Enrollment>> enrollments() async =>
      (await _list('/admin/matriculas')).map((e) {
        final raw = _s(e['status']);
        return Enrollment(
          id: _i(e['id']),
          scheduledCourseId: _i(e['scheduled_course_id']),
          studentName: _s(e['student_name']),
          document: _s(e['student_document']),
          courseName: _s(e['course_name']),
          branchName: _s(e['branch_name']),
          status: EnrollmentStatus.values
              .firstWhere((s) => s.name == raw, orElse: () => EnrollmentStatus.activo),
          date: _d(e['enrollment_date']),
        );
      }).toList();

  @override
  Future<List<Teacher>> teachers() async => (await _list('/admin/docentes'))
      .where((t) => t['is_active'] != false && t['deleted_at'] == null)
      .map((t) => Teacher(
            id: _i(t['id']),
            fullName: _s(t['full_name']),
            specialty: _s(t['specialty']),
          ))
      .toList();

  @override
  Future<List<ClassroomSchedule>> classroomSchedules(int id) async {
    final d = await _send('GET', '/admin/aulas/$id/horarios') as Map;
    return ((d['schedules'] as List?) ?? const []).cast<Map<String, dynamic>>().map((s) {
      final st = _s(s['status']);
      return ClassroomSchedule(
        courseName: _s(s['course_name']),
        teacherName: s['teacher_name'] as String?,
        day: _s(s['day_of_week']),
        startTime: _s(s['start_time']),
        endTime: _s(s['end_time']),
        startDate: _d(s['start_date']),
        endDate: _d(s['end_date']),
        state: st == 'finalizado'
            ? ScheduleState.finalizado
            : st == 'programado'
                ? ScheduleState.programado
                : ScheduleState.enCurso,
      );
    }).toList();
  }

  // ── Sedes y aulas ───────────────────────────────────────────────────────
  Map<String, dynamic> _branchBody(BranchInput i) => {
        'name': i.name,
        if (i.code.isNotEmpty) 'code': i.code,
        'address': i.address,
        'phone': i.phone,
      };

  @override
  Future<void> createBranch(BranchInput input) =>
      _send('POST', '/admin/sedes', body: _branchBody(input));
  @override
  Future<void> updateBranch(int id, BranchInput input) =>
      _send('PUT', '/admin/sedes/$id', body: _branchBody(input));
  @override
  Future<void> deleteBranch(int id) => _send('DELETE', '/admin/sedes/$id', rule: true);
  @override
  Future<void> restoreBranch(int id) =>
      _send('PATCH', '/admin/sedes/$id/reactivar', rule: true);

  Map<String, dynamic> _roomBody(ClassroomInput i) =>
      {'name': i.name, 'capacity': i.capacity, 'branch_id': i.branchId};

  @override
  Future<void> createClassroom(ClassroomInput input) =>
      _send('POST', '/admin/aulas', body: _roomBody(input));
  @override
  Future<void> updateClassroom(int id, ClassroomInput input) =>
      _send('PUT', '/admin/aulas/$id', body: _roomBody(input));
  @override
  Future<void> deleteClassroom(int id) => _send('DELETE', '/admin/aulas/$id', rule: true);

  // ── Matrículas ──────────────────────────────────────────────────────────
  @override
  Future<StudentLookup> lookupStudent(String document, {int? scheduledCourseId}) async {
    final d = await _send('GET', '/admin/alumnos/buscar-dni', query: {
      'document': document,
      if (scheduledCourseId != null) 'scheduled_course_id': scheduledCourseId,
    }) as Map;
    if (d['found'] != true) return const StudentLookup.notFound();
    final g = d['guardian'];
    return StudentLookup(
      student: Student(
        document: _s(d['document']),
        firstName: _s(d['first_name']),
        paternalSurname: _s(d['paternal_surname']),
        maternalSurname: _s(d['maternal_surname']),
        birthDate: d['birth_date'] == null ? null : _d(d['birth_date']),
        phone: _s(d['phone']),
        email: _s(d['email']),
        guardian: g is Map
            ? Guardian(
                document: _s(g['document']),
                firstName: _s(g['first_name'] ?? g['full_name']),
                paternalSurname: _s(g['paternal_surname']),
                maternalSurname: _s(g['maternal_surname']),
                phone: _s(g['phone']),
                email: _s(g['email']),
              )
            : null,
      ),
      alreadyEnrolled: d['already_enrolled'] == true,
      enrolledScheduledIds: [
        for (final x in (d['enrolled_course_ids'] as List?) ?? const []) _i(x)
      ],
    );
  }

  @override
  Future<void> enroll(EnrollmentInput i) {
    final g = i.guardian;
    return _send('POST', '/admin/matriculas', body: {
      'scheduled_course_id': i.scheduledCourseId,
      'student_document': i.document,
      if (i.firstName.isNotEmpty) 'first_name': i.firstName,
      if (i.paternalSurname.isNotEmpty) 'paternal_surname': i.paternalSurname,
      if (i.maternalSurname.isNotEmpty) 'maternal_surname': i.maternalSurname,
      if (i.birthDate != null) 'birth_date': _ymd(i.birthDate!),
      if (i.phone.isNotEmpty) 'phone': i.phone,
      if (i.email.isNotEmpty) 'email': i.email,
      if (g != null) ...{
        'has_guardian': true,
        'guardian_document': g.document,
        'guardian_first_name': g.firstName,
        'guardian_paternal_surname': g.paternalSurname,
        if (g.maternalSurname.isNotEmpty) 'guardian_maternal_surname': g.maternalSurname,
        if (g.phone.isNotEmpty) 'guardian_phone': g.phone,
        if (g.email.isNotEmpty) 'guardian_email': g.email,
      },
      if (i.enrollmentDate != null) 'enrollment_date': _ymd(i.enrollmentDate!),
      'status': i.status.name,
    });
  }

  @override
  Future<void> changeEnrollmentStatus(int id, EnrollmentStatus status) =>
      _send('PUT', '/admin/matriculas/$id/status', body: {'status': status.name}, rule: true);
  @override
  Future<void> deleteEnrollment(int id) =>
      _send('DELETE', '/admin/matriculas/$id', rule: true);

  // ── Aperturas ───────────────────────────────────────────────────────────
  Map<String, dynamic> _scheduledBody(ScheduledCourseInput i) => {
        'course_id': i.courseId,
        'branch_id': i.branchId,
        'classroom_id': i.classroomId,
        'teacher_id': i.teacherId,
        'start_date': _ymd(i.startDate),
        'days': [for (final d in i.days) _dayKey(d)],
        'start_time': i.startTime,
        'end_time': i.endTime,
      };

  @override
  Future<void> createScheduledCourse(ScheduledCourseInput input) =>
      _send('POST', '/admin/cursos-aperturados', body: _scheduledBody(input));
  @override
  Future<void> updateScheduledCourse(int id, ScheduledCourseInput input) =>
      _send('PUT', '/admin/cursos-aperturados/$id', body: _scheduledBody(input));
  @override
  Future<void> deleteScheduledCourse(int id) =>
      _send('DELETE', '/admin/cursos-aperturados/$id', rule: true);

  // ── Oferta académica ────────────────────────────────────────────────────
  Map<String, dynamic> _careerBody(CareerInput i) => {
        'name': i.name,
        'description': i.description,
        if (i.durationInWeeks != null) 'duration_in_weeks': i.durationInWeeks,
        'modules': [
          for (var k = 0; k < i.moduleIds.length; k++) {'id': i.moduleIds[k], 'order': k + 1}
        ],
        'branch_ids': i.branchIds,
      };

  @override
  Future<void> createCareer(CareerInput input) =>
      _send('POST', '/admin/carreras', body: _careerBody(input));
  @override
  Future<void> updateCareer(int id, CareerInput input) =>
      _send('PUT', '/admin/carreras/$id', body: _careerBody(input));
  @override
  Future<void> deleteCareer(int id) => _send('DELETE', '/admin/carreras/$id', rule: true);

  Map<String, dynamic> _moduleBody(ModuleInput i) => {
        'name': i.name,
        'description': i.description,
        'duration_in_weeks': i.durationInWeeks,
        'course_ids': i.courseIds,
      };

  @override
  Future<void> createModule(ModuleInput input) =>
      _send('POST', '/admin/modulos', body: _moduleBody(input));
  @override
  Future<void> updateModule(int id, ModuleInput input) =>
      _send('PUT', '/admin/modulos/$id', body: _moduleBody(input));
  @override
  Future<void> deleteModule(int id) => _send('DELETE', '/admin/modulos/$id', rule: true);

  Map<String, dynamic> _courseBody(CourseInput i) => {
        'name': i.name,
        'description': i.description,
        'duration_in_weeks': i.durationInWeeks,
        'is_workshop': i.isWorkshop,
        'module_id': i.isWorkshop ? null : i.moduleId,
      };

  @override
  Future<void> createCourse(CourseInput input) =>
      _send('POST', '/admin/talleres', body: _courseBody(input));
  @override
  Future<void> updateCourse(int id, CourseInput input) =>
      _send('PUT', '/admin/talleres/$id', body: _courseBody(input));
  @override
  Future<void> deleteCourse(int id) => _send('DELETE', '/admin/talleres/$id', rule: true);

  // ── Asistencias ─────────────────────────────────────────────────────────
  String _area(bool teacher) => teacher ? '/docente' : '/admin';

  @override
  Future<List<ClassSession>> sessions(
          {required bool teacher, required DateTime date}) async =>
      (await _list('${_area(teacher)}/asistencias/sesiones',
              query: {'date': _ymd(date)}))
          .map(ClassSession.fromJson)
          .toList();

  @override
  Future<void> saveRoster(int courseId,
          {required bool teacher,
          required DateTime date,
          required List<SessionStudent> students}) =>
      _send('POST', '${_area(teacher)}/asistencias/nomina', rule: true, body: {
        'scheduled_course_id': courseId,
        'date': _ymd(date),
        'entries': [
          for (final s in students)
            {
              'student_id': s.studentId,
              'status': s.status.name,
              if (s.originCourseId != null)
                'origin_scheduled_course_id': s.originCourseId,
              if (s.notes.isNotEmpty) 'notes': s.notes,
            }
        ],
      });

  @override
  Future<CrossStudent?> findForAttendance(String document,
      {required bool teacher, required DateTime date}) async {
    final d = await _send('GET', '${_area(teacher)}/asistencias/buscar-dni',
        query: {'document': document, 'date': _ymd(date)}) as Map;
    return d['found'] == true ? CrossStudent.fromJson(d['data'] as Json) : null;
  }

  // ── Personas ────────────────────────────────────────────────────────────
  @override
  Future<List<Person>> people(PersonKind kind,
          {bool includeInactive = false}) async =>
      (await _list('/admin/${kind.path}',
              query: includeInactive ? {'include_inactive': 1} : null))
          .map(Person.new)
          .toList();

  @override
  Future<Person> student(int id) async {
    final d = await _send('GET', '/admin/alumnos/$id') as Map;
    return Person(d['data'] as Json);
  }

  @override
  Future<void> savePerson(PersonKind kind, Json body, {int? id}) => _send(
        id == null ? 'POST' : 'PUT',
        '/admin/${kind.path}${id == null ? '' : '/$id'}',
        body: body,
        rule: true,
      );

  @override
  Future<void> deactivatePerson(PersonKind kind, int id) =>
      _send('DELETE', '/admin/${kind.path}/$id', rule: true);
  @override
  Future<void> restorePerson(PersonKind kind, int id) =>
      _send('PATCH', '/admin/${kind.path}/$id/reactivar', rule: true);

  @override
  Future<void> admitToCareer(
          {required int studentId,
          required int careerId,
          required int branchId,
          required CareerStatus status}) =>
      _send('POST', '/admin/student-careers', rule: true, body: {
        'student_id': studentId,
        'career_id': careerId,
        'branch_id': branchId,
        'status': status.value,
      });

  @override
  Future<void> setCareerStatus(int recordId, CareerStatus status) =>
      _send('PUT', '/admin/student-careers/$recordId',
          rule: true, body: {'status': status.value});
  @override
  Future<void> deleteStudentCareer(int recordId) =>
      _send('DELETE', '/admin/student-careers/$recordId', rule: true);

  // ── Docente ─────────────────────────────────────────────────────────────
  @override
  Future<List<CourseOffer>> teacherCourses() async =>
      (await _list('/docente/cursos')).map(CourseOffer.fromJson).toList();

  @override
  Future<List<CourseMember>> teacherCourseMembers(int courseId) async {
    final d = await _send('GET', '/docente/cursos/$courseId') as Map;
    return (((d['data'] as Map)['students'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(CourseMember.fromJson)
        .toList();
  }

  // ── Estudiante y apoderado ──────────────────────────────────────────────
  static List<PortalEnrollment> _enrollmentList(Object? v) =>
      ((v as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(PortalEnrollment.fromJson)
          .toList();

  @override
  Future<MyCourses> myCourses() async {
    final d = await _send('GET', '/estudiante/cursos') as Map;
    return MyCourses(
      canEnroll: d['can_self_enroll'] == true,
      items: _enrollmentList(d['data']),
    );
  }

  @override
  Future<AttendanceHistory> myAttendances() async => AttendanceHistory.fromJson(
      await _send('GET', '/estudiante/asistencias') as Map<String, dynamic>);

  @override
  Future<List<Ward>> wards() async =>
      (await _list('/apoderado/estudiantes')).map(Ward.fromJson).toList();

  @override
  Future<List<PortalEnrollment>> wardCourses(int studentId) async {
    final d = await _send('GET', '/apoderado/estudiantes/$studentId') as Map;
    return _enrollmentList((d['data'] as Map)['enrollments']);
  }

  @override
  Future<AttendanceHistory> wardAttendances(int studentId) async =>
      AttendanceHistory.fromJson(await _send(
              'GET', '/apoderado/estudiantes/$studentId/asistencias')
          as Map<String, dynamic>);

  @override
  Future<List<CourseOffer>> availableCourses() async =>
      (await _list('/cursos-disponibles')).map(CourseOffer.fromJson).toList();

  @override
  Future<void> preEnroll(int courseId, {int? wardId}) => _send(
        'POST',
        wardId == null
            ? '/estudiante/matriculas'
            : '/apoderado/estudiantes/$wardId/matriculas',
        body: {'scheduled_course_id': courseId},
        rule: true,
      );

  @override
  Future<void> cancelPreEnrollment(int enrollmentId,
          {required bool asGuardian}) =>
      _send(
        'DELETE',
        '${asGuardian ? '/apoderado' : '/estudiante'}/matriculas/$enrollmentId',
        rule: true,
      );

  @override
  Future<void> updatePreEnrollment(int enrollmentId,
          {required bool asGuardian, int? courseId, String? notes}) =>
      _send(
        'PUT',
        '${asGuardian ? '/apoderado' : '/estudiante'}/matriculas/$enrollmentId',
        body: {
          if (courseId != null) 'scheduled_course_id': courseId,
          if (notes != null) 'notes': notes,
        },
        rule: true,
      );

  @override
  Future<ContactData> contactData() async {
    final d = await _send('GET', '/perfil') as Map;
    return ContactData.fromJson(d['data'] as Map<String, dynamic>);
  }

  @override
  Future<void> updateContactData(ContactData data) => _send(
        'PUT',
        '/perfil',
        body: {
          'email': data.email,
          'phone': data.phone,
          'birth_date':
              data.birthDate == null ? null : _ymd(data.birthDate!),
        },
        rule: true,
      );

  @override
  Future<void> changePassword(String current, String next) => _send(
        'PUT',
        '/perfil/password',
        body: {
          'current_password': current,
          'password': next,
          'password_confirmation': next,
        },
        rule: true,
      );
}
