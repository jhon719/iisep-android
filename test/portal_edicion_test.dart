// Las dos ediciones del portal en un teléfono angosto (360 px).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iisep_app/data/portal.dart';
import 'package:iisep_app/data/providers.dart';
import 'package:iisep_app/data/repositories.dart';
import 'package:iisep_app/features/portal/contact_card.dart';
import 'package:iisep_app/features/portal/edit_enrollment_dialog.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

class _Fake implements PortalRepository {
  ContactData? saved;
  (int?, String?)? sent;
  String? reject;

  @override
  Future<ContactData> contactData() async =>
      const ContactData(email: 'a@b.pe', phone: '999');

  @override
  Future<void> updateContactData(ContactData data) async => saved = data;

  @override
  Future<List<CourseOffer>> availableCourses() async => [
        CourseOffer(
            id: 2,
            name: 'Ensamblaje y Mantenimiento de Computadoras Personales',
            branch: 'Sede Puente Piedra',
            classroom: 'Aula 1',
            teacher: 'Docente',
            schedule: 'Lunes, Miércoles, Viernes 18:00–20:00',
            start: DateTime(2027, 1, 4),
            end: DateTime(2027, 3, 1),
            enrolled: 0,
            capacity: 20),
      ];

  @override
  Future<void> updatePreEnrollment(int enrollmentId,
      {required bool asGuardian, int? courseId, String? notes}) async {
    if (reject != null) throw BusinessRuleException(reject!);
    sent = (courseId, notes);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _enrollment = PortalEnrollment(
    id: 7,
    courseId: 1,
    name: 'Ofimática Empresarial',
    branch: 'Sede Comas',
    classroom: 'Aula 2',
    teacher: 'Docente',
    schedule: 'Sábado 08:00–12:00',
    status: 'preinscrito',
    statusLabel: 'Preinscrito',
    canModify: true,
    start: null,
    end: null,
    summary: AttendanceSummary());

Future<void> _pump(WidgetTester t, _Fake repo, Widget child) async {
  t.view.physicalSize = const Size(360, 740);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [portalRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  testWidgets('mis datos: valida y guarda', (t) async {
    final repo = _Fake();
    await _pump(t, repo, const ContactCard());
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(2), '31022001');
    await t.tap(find.text('Guardar mis datos'));
    await t.pumpAndSettle();
    expect(repo.saved, isNull);
    expect(find.text('Usa dd/mm/aaaa'), findsOneWidget);
    await t.enterText(fields.at(2), '09032001');
    await t.tap(find.text('Guardar mis datos'));
    await t.pumpAndSettle();
    expect(repo.saved!.email, 'a@b.pe');
    expect(repo.saved!.birthDate, DateTime(2001, 3, 9));
  });

  testWidgets('preinscripción: envía solo lo cambiado y muestra el rechazo',
      (t) async {
    final repo = _Fake()..reject = 'No quedan vacantes.';
    await _pump(
        t, repo, const EditEnrollmentDialog(_enrollment, asGuardian: false));
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Ensamblaje').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('No quedan vacantes.'), findsOneWidget);
    repo.reject = null;
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(repo.sent, (2, null));
  });
}
