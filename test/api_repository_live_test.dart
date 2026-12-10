// Prueba contra un backend real: IISEP_API=http://127.0.0.1:8790 flutter test test/api_repository_live_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iisep_app/data/api_repository.dart';
import 'package:iisep_app/data/models.dart';
import 'package:iisep_app/data/repositories.dart';

void main() {
  final url = Platform.environment['IISEP_API'];
  group('ApiRepository en vivo', () {
    late ApiRepository api;
    setUp(() => api = ApiRepository(url!));

    test('login incorrecto', () async {
      expect(() => api.login('admin', 'mala'), throwsA(isA<AuthException>()));
    });

    test('login y lecturas', () async {
      final u = await api.login('admin', 'admin123');
      expect(u.position, StaffPosition.admin);
      expect(u.isGlobal, isTrue);
      final b = await api.branches();
      expect(b, isNotEmpty);
      expect(b.first.classrooms, isNotEmpty);
      expect((await api.careers()).first.moduleIds, isNotEmpty);
      expect(await api.modules(), isNotEmpty);
      expect(await api.courses(), isNotEmpty);
      final sc = await api.scheduledCourses();
      expect(sc, isNotEmpty);
      expect(sc.first.days, isNotEmpty);
      expect(sc.first.startTime, matches(RegExp(r'^\d\d:\d\d')));
      expect(await api.enrollments(), isNotEmpty);
      expect(await api.teachers(), isNotEmpty);
      expect(await api.classroomSchedules(b.first.classrooms.first.id), isNotNull);
      final l = await api.lookupStudent('74567890');
      expect(l.found, isTrue);
    });

    test('escritura: sede, aula, validación y regla', () async {
      await api.login('admin', 'admin123');
      final n = DateTime.now().millisecondsSinceEpoch % 100000;
      await api.createBranch(BranchInput(name: 'Sede Prueba $n', address: 'Av. X', phone: '999'));
      var all = await api.branches();
      final nueva = all.firstWhere((x) => x.name == 'Sede Prueba $n');
      // nombre repetido -> error por campo
      expect(() => api.createBranch(BranchInput(name: 'Sede Prueba $n')),
          throwsA(isA<ValidationException>()));
      await api.createClassroom(ClassroomInput(name: 'Aula P$n', capacity: 10, branchId: nueva.id));
      all = await api.branches();
      final aula = all.firstWhere((x) => x.id == nueva.id).classrooms.single;
      await api.updateClassroom(aula.id, ClassroomInput(name: 'Aula P$n', capacity: 12, branchId: nueva.id));
      await api.deleteClassroom(aula.id);
      await api.deleteBranch(nueva.id);
      expect((await api.inactiveBranches()).any((x) => x.id == nueva.id), isTrue);
      await api.restoreBranch(nueva.id);
      await api.deleteBranch(nueva.id);
      // regla de negocio: borrar sede con cursos
      expect(() => api.deleteBranch(1), throwsA(isA<BusinessRuleException>()));
    });

    test('sesión caducada tras logout', () async {
      await api.login('admin', 'admin123');
      await api.logout();
      expect(() => api.branches(), throwsA(isA<AuthException>()));
    });
  }, skip: url == null ? 'defina IISEP_API' : false);
}
