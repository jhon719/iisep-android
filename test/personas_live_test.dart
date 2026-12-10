// Personas y asistencia cruzada contra un backend LOCAL recién sembrado:
// IISEP_API=http://127.0.0.1:8790 flutter test test/personas_live_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iisep_app/data/api_repository.dart';
import 'package:iisep_app/data/people.dart';
import 'package:iisep_app/data/portal.dart';
import 'package:iisep_app/data/repositories.dart';

void main() {
  final url = Platform.environment['IISEP_API'];
  group('Personas en vivo', () {
    late ApiRepository api;
    final stamp = DateTime.now().millisecondsSinceEpoch % 1000000;
    String dni(int n) => '$n${stamp.toString().padLeft(6, '0')}';

    setUpAll(() async {
      api = ApiRepository(url!);
      await api.login('admin', 'admin123');
    });

    Future<Person> find(PersonKind k, String doc,
            {bool inactive = false}) async =>
        (await api.people(k, includeInactive: inactive))
            .firstWhere((p) => p.document == doc);

    Map<String, dynamic> base(String doc, String name) => {
          'document_type': 'dni',
          'document': doc,
          'first_name': name,
          'paternal_surname': 'Prueba',
          'maternal_surname': '',
          'birth_date': null,
          'phone': '',
          'email': '',
        };

    test('docente: alta, edición, baja y reactivación', () async {
      final doc = dni(11);
      await api.savePerson(
          PersonKind.teacher, {...base(doc, 'Ada'), 'specialty': 'Redes'});
      var t = await find(PersonKind.teacher, doc);
      await api.savePerson(
          PersonKind.teacher, {...base(doc, 'Ada'), 'specialty': 'Soporte'},
          id: t.id);
      expect((await find(PersonKind.teacher, doc)).text('specialty'), 'Soporte');
      await api.deactivatePerson(PersonKind.teacher, t.id);
      t = await find(PersonKind.teacher, doc, inactive: true);
      expect(t.active, isFalse);
      await api.restorePerson(PersonKind.teacher, t.id);
      expect((await find(PersonKind.teacher, doc)).active, isTrue);
    });

    test('personal: alta con sede y baja', () async {
      final doc = dni(22);
      final branch = (await api.branches()).first.id;
      await api.savePerson(PersonKind.staff,
          {...base(doc, 'Beto'), 'position': 'recep', 'branch_id': branch});
      final p = await find(PersonKind.staff, doc);
      expect(p.branchId, branch);
      await api.deactivatePerson(PersonKind.staff, p.id);
    });

    test('alumno: alta con apoderado, quitarlo y admitir en carrera', () async {
      final doc = dni(33);
      await api.savePerson(PersonKind.student, {
        ...base(doc, 'Caro'),
        'has_guardian': true,
        'guardian_document': dni(44),
        'guardian_first_name': 'Dora',
        'guardian_paternal_surname': 'Prueba',
      });
      final id = (await find(PersonKind.student, doc)).id;
      expect((await api.student(id)).guardian?['document'], dni(44));
      await api.savePerson(
          PersonKind.student, {...base(doc, 'Carola'), 'has_guardian': false},
          id: id);
      final s = await api.student(id);
      expect(s.guardian, isNull);
      expect(s.text('first_name'), 'Carola');

      final career =
          (await api.careers()).firstWhere((c) => c.branchIds.isNotEmpty);
      await api.admitToCareer(
          studentId: id,
          careerId: career.id,
          branchId: career.branchIds.first,
          status: CareerStatus.activo);
      var record = (await api.student(id)).careers.single;
      await api.setCareerStatus(record.id, CareerStatus.enReserva);
      record = (await api.student(id)).careers.single;
      expect(record.status, CareerStatus.enReserva);
      await expectLater(api.deactivatePerson(PersonKind.student, id),
          throwsA(isA<BusinessRuleException>()));
      await api.deleteStudentCareer(record.id);
      await api.deactivatePerson(PersonKind.student, id);
    });

    test('docente: asistencia cruzada', () async {
      final teacher = ApiRepository(url!);
      await teacher.login('mrojas', 'docente123');
      final today = DateTime.now();
      final sessions = await teacher.sessions(teacher: true, date: today);
      final target = sessions.first;
      final listed = {for (final s in target.students) s.studentId};
      CrossStudent? other;
      for (final e in await api.enrollments()) {
        final found = await teacher.findForAttendance(e.document,
            teacher: true, date: today);
        if (found != null &&
            !listed.contains(found.studentId) &&
            found.courses.any((c) => c.id != target.courseId)) {
          other = found;
          break;
        }
      }
      expect(other, isNotNull);
      final origin = other!.courses.firstWhere((c) => c.id != target.courseId);
      await teacher.saveRoster(target.courseId, teacher: true, date: today,
          students: [
            ...target.students,
            SessionStudent(
              studentId: other.studentId,
              name: other.name,
              document: other.document,
              status: AttendanceStatus.presente,
              originCourseId: origin.id,
            ),
          ]);
      final again = (await teacher.sessions(teacher: true, date: today))
          .firstWhere((s) => s.courseId == target.courseId);
      expect(
          again.students
              .firstWhere((s) => s.studentId == other!.studentId)
              .originCourseId,
          origin.id);
    });
  }, skip: url == null ? 'defina IISEP_API' : false);
}
