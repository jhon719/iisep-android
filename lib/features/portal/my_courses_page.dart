import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';
import 'common.dart';
import 'edit_enrollment_dialog.dart';

/// Tarjeta de una matrícula; permite cambiar o anular la preinscripción cuando
/// el servidor lo autoriza.
class EnrollmentCard extends ConsumerWidget {
  const EnrollmentCard(this.e,
      {super.key, required this.asGuardian, required this.onChanged});
  final PortalEnrollment e;
  final bool asGuardian;
  final VoidCallback onChanged;

  static (Color, Color) _colors(String status) => switch (status) {
        'preinscrito' => (Tk.warn, Tk.warnSoft),
        'retirado' || 'anulado' => (Tk.danger, Tk.dangerSoft),
        _ => (Tk.primary, Tk.primarySoft),
      };

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Anular preinscripción'),
        content: Text('Se anulará la preinscripción en ${e.name}.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Volver')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Anular')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(portalRepositoryProvider)
          .cancelPreEnrollment(e.id, asGuardian: asGuardian);
      onChanged();
      if (context.mounted) snack(context, 'Preinscripción anulada.');
    } catch (err) {
      if (context.mounted) snack(context, '$err');
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EditEnrollmentDialog(e, asGuardian: asGuardian),
    );
    if (saved != true) return;
    onChanged();
    ref.invalidate(availableCoursesProvider);
    if (context.mounted) snack(context, 'Preinscripción actualizada.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => InfoCard(
        title: e.name,
        pill: Pill(e.statusLabel,
            fg: _colors(e.status).$1, bg: _colors(e.status).$2),
        lines: [
          '${e.branch} · ${e.classroom}',
          e.teacher,
          e.schedule,
          'Del ${shortDate(e.start)} al ${shortDate(e.end)}',
          if (e.notes.isNotEmpty) 'Nota: ${e.notes}',
          e.summary.text,
        ],
        footer: e.canModify
            ? Wrap(
                spacing: Tk.s2,
                runSpacing: Tk.s2,
                children: [
                  FilledButton(
                    onPressed: () => _edit(context, ref),
                    child: const Text('Cambiar'),
                  ),
                  OutlinedButton(
                    onPressed: () => _cancel(context, ref),
                    child: const Text('Anular preinscripción'),
                  ),
                ],
              )
            : null,
      );
}

class MyCoursesPage extends ConsumerWidget {
  const MyCoursesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
        title: 'Mis cursos',
        subtitle: 'Tus matrículas y horarios',
        child: AsyncBody<MyCourses>(
          value: ref.watch(myCoursesProvider),
          onRetry: () => ref.invalidate(myCoursesProvider),
          builder: (data) => data.items.isEmpty
              ? const EmptyState('Todavía no tienes cursos.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final e in data.items)
                      EnrollmentCard(e,
                          asGuardian: false,
                          onChanged: () => ref.invalidate(myCoursesProvider)),
                  ],
                ),
        ),
      );
}

class WardsPage extends ConsumerWidget {
  const WardsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
        title: 'Mis estudiantes',
        subtitle: 'Cursos y asistencia de quienes representas',
        child: CardList<Ward>(
          value: ref.watch(wardsProvider),
          onRetry: () => ref.invalidate(wardsProvider),
          empty: 'No tienes estudiantes a tu cargo.',
          item: (w) => InfoCard(
            title: w.name,
            lines: ['DNI ${w.document}', w.careers.join(', ')],
            onTap: () => Navigator.of(context, rootNavigator: true)
                .push(MaterialPageRoute<void>(builder: (_) => _WardPage(w))),
          ),
        ),
      );
}

class _WardPage extends ConsumerWidget {
  const _WardPage(this.ward);
  final Ward ward;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ward.studentId;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(ward.name),
          bottom: const TabBar(
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.white,
              tabs: [Tab(text: 'Cursos'), Tab(text: 'Asistencias')]),
        ),
        body: TabBarView(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.all(Tk.s4),
              child: CardList<PortalEnrollment>(
                value: ref.watch(wardCoursesProvider(id)),
                onRetry: () => ref.invalidate(wardCoursesProvider(id)),
                empty: 'No tiene cursos todavía.',
                item: (e) => EnrollmentCard(e,
                    asGuardian: true,
                    onChanged: () => ref.invalidate(wardCoursesProvider(id))),
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.all(Tk.s4),
              child: AsyncBody<AttendanceHistory>(
                value: ref.watch(wardAttendancesProvider(id)),
                onRetry: () => ref.invalidate(wardAttendancesProvider(id)),
                builder: HistoryList.new,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
