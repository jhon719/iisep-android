/// Datos y contrato de asistencias y de los portales de docente, estudiante y
/// apoderado (`/api/docente`, `/api/estudiante`, `/api/apoderado`).
library;

typedef Json = Map<String, dynamic>;

String _s(Object? v) => v == null ? '' : '$v';
int _i(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
int? _n(Object? v) => v == null ? null : _i(v);
DateTime? _d(Object? v) => DateTime.tryParse(_s(v));
List<Json> _rows(Object? v) => ((v as List?) ?? const []).cast<Json>();

enum AttendanceStatus {
  presente('Presente'),
  tardanza('Tardanza'),
  falta('Falta'),
  justificado('Justificado');

  const AttendanceStatus(this.label);
  final String label;

  static AttendanceStatus parse(Object? v) => AttendanceStatus.values
      .firstWhere((s) => s.name == v, orElse: () => AttendanceStatus.falta);
}

class AttendanceSummary {
  const AttendanceSummary(
      {this.total = 0,
      this.present = 0,
      this.late = 0,
      this.absent = 0,
      this.excused = 0});
  factory AttendanceSummary.fromJson(Object? v) {
    final j = v is Map ? v : const {};
    return AttendanceSummary(
      total: _i(j['total']),
      present: _i(j['presente']),
      late: _i(j['tardanza']),
      absent: _i(j['falta']),
      excused: _i(j['justificado']),
    );
  }
  final int total, present, late, absent, excused;

  String get text => total == 0
      ? 'Sin asistencias registradas'
      : 'Presente $present · Tardanza $late · Falta $absent · Justificado $excused';
}

/// «Lunes, Miércoles 08:00–10:00» a partir de los horarios de una apertura.
String scheduleText(Object? schedules) {
  final byTime = <String, List<String>>{};
  const order = [
    'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo'
  ];
  final sorted = [..._rows(schedules)]..sort((a, b) => order
      .indexOf(_s(a['day_of_week']))
      .compareTo(order.indexOf(_s(b['day_of_week']))));
  for (final s in sorted) {
    byTime
        .putIfAbsent('${_s(s['start_time'])}–${_s(s['end_time'])}', () => [])
        .add(_s(s['day_label']));
  }
  return [for (final e in byTime.entries) '${e.value.join(', ')} ${e.key}']
      .join(' · ');
}

/// Apertura de curso (las del docente y las disponibles para preinscribirse).
class CourseOffer {
  const CourseOffer({
    required this.id,
    required this.name,
    required this.branch,
    required this.classroom,
    required this.teacher,
    required this.schedule,
    required this.start,
    required this.end,
    required this.enrolled,
    required this.capacity,
    this.seats,
    this.full = false,
  });
  factory CourseOffer.fromJson(Json j) => CourseOffer(
        id: _i(j['id']),
        name: _s(j['course_name']),
        branch: _s(j['branch_name']),
        classroom: _s(j['classroom_name']),
        teacher: _s(j['teacher_name']),
        schedule: scheduleText(j['schedules']),
        start: _d(j['start_date']),
        end: _d(j['end_date']),
        enrolled: _i(j['active_enrollments_count']),
        capacity: _i(j['capacity']),
        seats: _n(j['available_seats']),
        full: j['is_full'] == true,
      );
  final int id;
  final String name, branch, classroom, teacher, schedule;
  final DateTime? start, end;
  final int enrolled, capacity;
  final int? seats;
  final bool full;
}

/// Alumno de un curso del docente.
class CourseMember {
  const CourseMember(
      {required this.name,
      required this.document,
      required this.phone,
      required this.summary});
  factory CourseMember.fromJson(Json j) => CourseMember(
        name: _s(j['full_name']),
        document: _s(j['document']),
        phone: _s(j['phone']),
        summary: AttendanceSummary.fromJson(j['attendance_summary']),
      );
  final String name, document, phone;
  final AttendanceSummary summary;
}

class SessionStudent {
  const SessionStudent({
    required this.studentId,
    required this.name,
    required this.document,
    required this.status,
    this.saved = false,
    this.notes = '',
    this.originCourseId,
  });
  factory SessionStudent.fromJson(Json j) => SessionStudent(
        studentId: _i(j['student_id']),
        name: _s(j['full_name']),
        document: _s(j['document_number']),
        status: AttendanceStatus.parse(j['status']),
        saved: j['attendance_id'] != null,
        notes: _s(j['notes']),
        originCourseId: _n(j['origin_scheduled_course_id']),
      );
  final int studentId;
  final String name, document, notes;
  final AttendanceStatus status;
  final bool saved;
  final int? originCourseId; // asistencia cruzada

  SessionStudent withStatus(AttendanceStatus value) => SessionStudent(
        studentId: studentId,
        name: name,
        document: document,
        status: value,
        saved: saved,
        notes: notes,
        originCourseId: originCourseId,
      );
}

/// Clase de un día concreto con su lista.
class ClassSession {
  const ClassSession({
    required this.courseId,
    required this.name,
    required this.branch,
    required this.classroom,
    required this.teacher,
    required this.timeRange,
    required this.days,
    required this.isDayOfClass,
    required this.students,
  });
  factory ClassSession.fromJson(Json j) => ClassSession(
        courseId: _i(j['id']),
        name: _s(j['course_name']),
        branch: _s(j['branch_name']),
        classroom: _s(j['classroom_name']),
        teacher: _s(j['teacher_name']),
        timeRange: _s(j['time_range']),
        days: _s(j['day_of_week']),
        isDayOfClass: j['is_today'] == true,
        students: _rows(j['students']).map(SessionStudent.fromJson).toList(),
      );
  final int courseId;
  final String name, branch, classroom, teacher, timeRange, days;
  final bool isDayOfClass;
  final List<SessionStudent> students;
}

/// Matrícula vista por el estudiante o su apoderado.
class PortalEnrollment {
  const PortalEnrollment({
    required this.id,
    required this.name,
    required this.branch,
    required this.classroom,
    required this.teacher,
    required this.schedule,
    this.courseId = 0,
    this.notes = '',
    required this.status,
    required this.statusLabel,
    required this.canModify,
    required this.start,
    required this.end,
    required this.summary,
  });
  factory PortalEnrollment.fromJson(Json j) => PortalEnrollment(
        id: _i(j['id']),
        name: _s(j['course_name']),
        branch: _s(j['branch_name']),
        classroom: _s(j['classroom_name']),
        teacher: _s(j['teacher_name']),
        schedule: scheduleText(j['schedules']),
        courseId: _i(j['scheduled_course_id']),
        notes: _s(j['notes']),
        status: _s(j['status']),
        statusLabel: _s(j['status_label']),
        canModify: j['can_modify'] == true,
        start: _d(j['start_date']),
        end: _d(j['end_date']),
        summary: AttendanceSummary.fromJson(j['attendance_summary']),
      );
  final int id;
  final int courseId; // apertura en la que está
  final String name, branch, classroom, teacher, schedule, status, statusLabel;
  final String notes;
  final bool canModify;
  final DateTime? start, end;
  final AttendanceSummary summary;
}

class MyCourses {
  const MyCourses({required this.canEnroll, required this.items});
  final bool canEnroll;
  final List<PortalEnrollment> items;
}

class AttendanceRecord {
  const AttendanceRecord(
      {required this.course,
      required this.date,
      required this.status,
      required this.time,
      required this.notes});
  factory AttendanceRecord.fromJson(Json j) => AttendanceRecord(
        course: _s(j['course_name']),
        date: _d(j['date']),
        status: AttendanceStatus.parse(j['status']),
        time: _s(j['registered_at']),
        notes: _s(j['notes']),
      );
  final String course, time, notes;
  final DateTime? date;
  final AttendanceStatus status;
}

class AttendanceHistory {
  const AttendanceHistory({required this.summary, required this.records});
  factory AttendanceHistory.fromJson(Json j) => AttendanceHistory(
        summary: AttendanceSummary.fromJson(j['summary']),
        records: _rows(j['data']).map(AttendanceRecord.fromJson).toList(),
      );
  final AttendanceSummary summary;
  final List<AttendanceRecord> records;
}

/// Estudiante representado por un apoderado.
class Ward {
  const Ward(
      {required this.studentId,
      required this.name,
      required this.document,
      required this.canEnroll,
      required this.careers});
  factory Ward.fromJson(Json j) => Ward(
        studentId: _i(j['student_id']),
        name: _s(j['full_name']),
        document: _s(j['document']),
        canEnroll: j['can_enroll'] == true,
        careers: [for (final c in _rows(j['careers'])) _s(c['career_name'])],
      );
  final int studentId;
  final String name, document;
  final bool canEnroll;
  final List<String> careers;
}

/// Datos que cada usuario puede cambiar de sí mismo.
class ContactData {
  const ContactData({this.email = '', this.phone = '', this.birthDate});
  factory ContactData.fromJson(Json j) => ContactData(
        email: _s(j['email']),
        phone: _s(j['phone']),
        birthDate: _d(j['birth_date']),
      );
  final String email, phone;
  final DateTime? birthDate;
}

abstract class PortalRepository {
  Future<List<ClassSession>> sessions(
      {required bool teacher, required DateTime date});
  Future<void> saveRoster(int courseId,
      {required bool teacher,
      required DateTime date,
      required List<SessionStudent> students});
  Future<List<CourseOffer>> teacherCourses();
  Future<List<CourseMember>> teacherCourseMembers(int courseId);
  Future<MyCourses> myCourses();
  Future<AttendanceHistory> myAttendances();
  Future<List<Ward>> wards();
  Future<List<PortalEnrollment>> wardCourses(int studentId);
  Future<AttendanceHistory> wardAttendances(int studentId);
  Future<List<CourseOffer>> availableCourses();

  /// Preinscripción propia, o del estudiante [wardId] si la hace su apoderado.
  Future<void> preEnroll(int courseId, {int? wardId});
  Future<void> cancelPreEnrollment(int enrollmentId,
      {required bool asGuardian});

  /// Cambia de curso o la nota; lo que va en null se deja como está.
  Future<void> updatePreEnrollment(int enrollmentId,
      {required bool asGuardian, int? courseId, String? notes});
  Future<ContactData> contactData();
  Future<void> updateContactData(ContactData data);
  Future<void> changePassword(String current, String next);
}
