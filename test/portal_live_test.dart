// Portales contra un backend LOCAL recién sembrado (escribe datos):
// IISEP_API=http://127.0.0.1:8790 flutter test test/portal_live_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iisep_app/data/api_repository.dart';
import 'package:iisep_app/data/models.dart';
import 'package:iisep_app/data/portal.dart';
import 'package:iisep_app/data/repositories.dart';
import 'package:iisep_app/data/token_store.dart';

void main() {
  final url = Platform.environment['IISEP_API'];
  group('Portales en vivo', () {
    final today = DateTime.now();

    test('la sesión se recupera con el token guardado y se borra al salir',
        () async {
      final store = MemoryTokenStore();
      await ApiRepository(url!, tokens: store).login('mrojas', 'docente123');
      final otra = ApiRepository(url, tokens: store);
      expect((await otra.restore())?.role, UserRole.teacher);
      await otra.logout();
      expect(await store.read(), isNull);
      expect(await ApiRepository(url, tokens: store).restore(), isNull);
    });

    test('docente: cursos, alumnos y pase de lista', () async {
      final api = ApiRepository(url!);
      await api.login('mrojas', 'docente123');
      final courses = await api.teacherCourses();
      expect(courses, isNotEmpty);
      expect(courses.first.schedule, isNotEmpty);
      await api.teacherCourseMembers(courses.first.id);
      final sessions = await api.sessions(teacher: true, date: today);
      final s = sessions.firstWhere((x) => x.students.isNotEmpty);
      final marked = [
        for (final x in s.students) x.withStatus(AttendanceStatus.tardanza)
      ];
      await api.saveRoster(s.courseId,
          teacher: true, date: today, students: marked);
      final again = (await api.sessions(teacher: true, date: today))
          .firstWhere((x) => x.courseId == s.courseId);
      expect(again.students.every((x) => x.saved), isTrue);
      expect(
          again.students.every((x) => x.status == AttendanceStatus.tardanza),
          isTrue);
    });

    test('personal: pase de lista de todas las clases', () async {
      final api = ApiRepository(url!);
      await api.login('admin', 'admin123');
      expect(await api.sessions(teacher: false, date: today), isNotEmpty);
    });

    test('estudiante: cursos, historial, preinscribir y anular', () async {
      final api = ApiRepository(url!);
      final u = await api.login('vrios', 'alumno123');
      expect(u.role, UserRole.student);
      final mine = await api.myCourses();
      expect(mine.canEnroll, isTrue);
      expect(mine.items, isNotEmpty);
      expect((await api.myAttendances()).records, isNotEmpty);
      final taken = {for (final e in mine.items) e.name};
      var done = false;
      for (final c in await api.availableCourses()) {
        if (c.full || taken.contains(c.name)) continue;
        try {
          await api.preEnroll(c.id);
        } on BusinessRuleException {
          continue; // curso cerrado a preinscripción: probar otro
        }
        final nueva = (await api.myCourses())
            .items
            .firstWhere((e) => e.name == c.name && e.canModify);
        await api.cancelPreEnrollment(nueva.id, asGuardian: false);
        done = true;
        break;
      }
      expect(done, isTrue);
      expect(() => api.changePassword('mala', 'otraclave123'),
          throwsA(isA<BusinessRuleException>()));
    });

    test('apoderado: estudiantes, cursos y asistencias', () async {
      final api = ApiRepository(url!);
      final u = await api.login('jmendoza', 'padre123');
      expect(u.role, UserRole.guardian);
      expect(u.roles, contains(UserRole.student));
      final wards = await api.wards();
      expect(wards, isNotEmpty);
      expect(await api.wardCourses(wards.first.studentId), isNotEmpty);
      expect((await api.wardAttendances(wards.first.studentId)).records,
          isNotEmpty);
    });
  }, skip: url == null ? 'defina IISEP_API' : false);
}
