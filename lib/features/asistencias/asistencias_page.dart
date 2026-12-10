import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import '../portal/common.dart';
import 'cross_dialog.dart';

typedef _Key = ({bool teacher, DateTime date});

final _sessionsProvider = FutureProvider.autoDispose.family((ref, _Key k) => ref
    .watch(portalRepositoryProvider)
    .sessions(teacher: k.teacher, date: k.date));

/// Pase de lista: clases de un día (el docente solo ve las suyas).
class AsistenciasPage extends ConsumerStatefulWidget {
  const AsistenciasPage({super.key});

  @override
  ConsumerState<AsistenciasPage> createState() => _AsistenciasPageState();
}

class _AsistenciasPageState extends ConsumerState<AsistenciasPage> {
  late DateTime _date = _today();

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 1),
      lastDate: _today(), // el servidor no admite fechas futuras
    );
    if (d != null) setState(() => _date = d);
  }

  @override
  Widget build(BuildContext context) {
    final teacher = ref.watch(authProvider).user?.role == UserRole.teacher;
    final key = (teacher: teacher, date: _date);
    return PageFrame(
      title: 'Asistencias',
      subtitle: 'Pase de lista por clase',
      actions: [
        OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(DateFormat('EEEE d MMMM', 'es').format(_date)),
        ),
      ],
      child: isDemo
          ? const EmptyState('No disponible en el modo demostración.')
          : CardList<ClassSession>(
              value: ref.watch(_sessionsProvider(key)),
              onRetry: () => ref.invalidate(_sessionsProvider(key)),
              empty: 'No hay clases para ese día.',
              item: (s) => InfoCard(
                title: s.name,
                pill: s.isDayOfClass ? const Pill('Con clase') : null,
                lines: [
                  '${s.days} · ${s.timeRange}',
                  '${s.branch} · ${s.classroom}',
                  if (!teacher) s.teacher,
                  'Alumnos: ${s.students.length} · Registrados: ${s.students.where((x) => x.saved).length}',
                ],
                onTap: () async {
                  await Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              RosterPage(s, teacher: teacher, date: _date)));
                  ref.invalidate(_sessionsProvider(key));
                },
              ),
            ),
    );
  }
}

class RosterPage extends ConsumerStatefulWidget {
  const RosterPage(this.session,
      {super.key, required this.teacher, required this.date});
  final ClassSession session;
  final bool teacher;
  final DateTime date;

  @override
  ConsumerState<RosterPage> createState() => _RosterPageState();
}

class _RosterPageState extends ConsumerState<RosterPage> {
  late List<SessionStudent> _students = widget.session.students;
  bool _busy = false;

  void _all(AttendanceStatus status) => setState(
      () => _students = [for (final s in _students) s.withStatus(status)]);

  Future<void> _addCross() async {
    final added = await showCrossDialog(context,
        teacher: widget.teacher,
        date: widget.date,
        courseId: widget.session.courseId,
        listed: {for (final s in _students) s.studentId});
    if (added != null && mounted) {
      setState(() => _students = [..._students, added]);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(portalRepositoryProvider).saveRoster(
          widget.session.courseId,
          teacher: widget.teacher,
          date: widget.date,
          students: _students);
      if (!mounted) return;
      snack(context, 'Asistencia guardada.');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      snack(context, '$e');
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.session.name)),
        body: ListView(
                padding: const EdgeInsets.all(Tk.s4),
                children: [
                  if (_students.isEmpty)
                    const EmptyState('Esta clase no tiene alumnos.')
                  else
                    OutlinedButton(
                      onPressed: () => _all(AttendanceStatus.presente),
                      child: const Text('Marcar a todos presentes'),
                    ),
                  const SizedBox(height: Tk.s2),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _addCross,
                    icon: const Icon(Icons.person_add_alt, size: 18),
                    label: const Text('Agregar alumno de otra clase'),
                  ),
                  const SizedBox(height: Tk.s3),
                  for (var i = 0; i < _students.length; i++)
                    InfoCard(
                      title: _students[i].name,
                      lines: [_students[i].document],
                      pill: _students[i].originCourseId == null
                          ? null
                          : const Pill('De otra clase'),
                      footer: Wrap(
                        spacing: Tk.s2,
                        children: [
                          for (final s in AttendanceStatus.values)
                            ChoiceChip(
                              label: Text(s.label),
                              selected: _students[i].status == s,
                              selectedColor: statusColors(s).$2,
                              onSelected: (_) => setState(() => _students = [
                                    ..._students
                                  ]..[i] = _students[i].withStatus(s)),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
        bottomNavigationBar: _students.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(Tk.s3),
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? 'Guardando…' : 'Guardar asistencia'),
                  ),
                ),
              ),
      );
}
