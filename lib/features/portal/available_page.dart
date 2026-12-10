import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import 'common.dart';

class AvailablePage extends ConsumerWidget {
  const AvailablePage({super.key});

  /// El apoderado elige para quién es; el estudiante se preinscribe a sí mismo.
  Future<void> _enroll(
      BuildContext context, WidgetRef ref, CourseOffer c) async {
    final guardian = ref.read(authProvider).user!.role == UserRole.guardian;
    final repo = ref.read(portalRepositoryProvider);
    int? wardId;
    try {
      if (guardian) {
        final wards = (await repo.wards()).where((w) => w.canEnroll).toList();
        if (!context.mounted) return;
        if (wards.isEmpty) {
          snack(context, 'No tienes estudiantes que puedas preinscribir.');
          return;
        }
        wardId = await showDialog<int>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: Text('¿A quién preinscribes en ${c.name}?'),
            children: [
              for (final w in wards)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, w.studentId),
                  child: Text(w.name),
                ),
            ],
          ),
        );
        if (wardId == null) return;
      } else {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Preinscripción'),
            content: Text('Te preinscribirás en ${c.name} (${c.branch}).'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Volver')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Confirmar')),
            ],
          ),
        );
        if (ok != true) return;
      }
      await repo.preEnroll(c.id, wardId: wardId);
      ref.invalidate(availableCoursesProvider);
      if (context.mounted) snack(context, 'Preinscripción registrada.');
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
        title: 'Cursos disponibles',
        subtitle: 'La matrícula se confirma en secretaría',
        child: CardList<CourseOffer>(
          value: ref.watch(availableCoursesProvider),
          onRetry: () => ref.invalidate(availableCoursesProvider),
          empty: 'No hay cursos abiertos por ahora.',
          item: (c) => InfoCard(
            title: c.name,
            lines: [
              '${c.branch} · ${c.classroom}',
              c.teacher,
              c.schedule,
              'Del ${shortDate(c.start)} al ${shortDate(c.end)}',
              if (c.seats != null) '${c.seats} vacantes',
            ],
            footer: FilledButton(
              onPressed: c.full ? null : () => _enroll(context, ref, c),
              child: Text(c.full ? 'Sin vacantes' : 'Preinscribir'),
            ),
          ),
        ),
      );
}
