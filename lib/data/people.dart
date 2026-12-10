/// Alumnos, docentes, personal y carreras de cada alumno (`/api/admin`), y la
/// búsqueda para asistencia cruzada.
library;

import 'portal.dart' show Json;

enum PersonKind {
  student('alumnos', 'Alumnos', 'alumno'),
  teacher('docentes', 'Docentes', 'docente'),
  staff('staff', 'Personal', 'trabajador');

  const PersonKind(this.path, this.plural, this.singular);
  final String path, plural, singular;
}

/// Ficha tal como la entrega el servidor; los formularios leen sus claves.
class Person {
  const Person(this.json);
  final Json json;

  int get id => json['id'] as int;
  String text(String key) => json[key] == null ? '' : '${json[key]}';
  String get name => text('full_name');
  String get document => text('document');
  bool get active => json['is_active'] != false;
  int? get branchId => json['branch_id'] as int?;
  Json? get guardian => json['guardian'] as Json?;
  List<StudentCareerRecord> get careers => [
        for (final c in (json['student_careers'] as List?) ?? const [])
          StudentCareerRecord.fromJson(c as Json)
      ];
}

enum CareerStatus {
  activo('activo', 'Activo'),
  enReserva('en_reserva', 'En reserva'),
  retirado('retirado', 'Retirado'),
  egresado('egresado', 'Egresado'),
  titulado('titulado', 'Titulado');

  const CareerStatus(this.value, this.label);
  final String value, label;

  static CareerStatus parse(Object? v) => CareerStatus.values
      .firstWhere((s) => s.value == v, orElse: () => CareerStatus.activo);
}

class StudentCareerRecord {
  const StudentCareerRecord(
      {required this.id,
      required this.career,
      required this.branch,
      required this.branchId,
      required this.admission,
      required this.status});
  factory StudentCareerRecord.fromJson(Json j) => StudentCareerRecord(
        id: j['id'] as int,
        career: '${j['career_name']}',
        branch: '${j['branch_name']}',
        branchId: j['branch_id'] as int,
        admission: DateTime.tryParse('${j['admission_date']}'),
        status: CareerStatus.parse(j['status']),
      );
  final int id, branchId;
  final String career, branch;
  final DateTime? admission;
  final CareerStatus status;
}

/// Alumno encontrado por documento para registrarlo en una clase ajena.
class CrossStudent {
  const CrossStudent(
      {required this.studentId,
      required this.name,
      required this.document,
      required this.courses});
  factory CrossStudent.fromJson(Json j) => CrossStudent(
        studentId: j['student_id'] as int,
        name: '${j['full_name']}',
        document: '${j['document']}',
        courses: [
          for (final e in (j['enrollments'] as List?) ?? const [])
            (
              id: (e as Json)['scheduled_course_id'] as int,
              label: '${e['course_name']} · ${e['branch_name']}',
            )
        ],
      );
  final int studentId;
  final String name, document;
  final List<({int id, String label})> courses; // matrículas vigentes
}

abstract class PeopleRepository {
  Future<List<Person>> people(PersonKind kind, {bool includeInactive = false});

  /// Ficha completa del alumno (trae apoderado y carreras).
  Future<Person> student(int id);

  /// Crea (id == null) o edita. [body] usa los nombres de campo del servidor.
  Future<void> savePerson(PersonKind kind, Json body, {int? id});
  Future<void> deactivatePerson(PersonKind kind, int id);
  Future<void> restorePerson(PersonKind kind, int id);

  Future<void> admitToCareer(
      {required int studentId,
      required int careerId,
      required int branchId,
      required CareerStatus status});
  Future<void> setCareerStatus(int recordId, CareerStatus status);
  Future<void> deleteStudentCareer(int recordId);

  Future<CrossStudent?> findForAttendance(String document,
      {required bool teacher, required DateTime date});
}
