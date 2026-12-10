import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/portal.dart';
import '../../shared/widgets.dart';
import 'common.dart';

class TeacherCoursesPage extends ConsumerWidget {
  const TeacherCoursesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
        title: 'Mis clases',
        subtitle: 'Cursos a tu cargo',
        child: CardList<CourseOffer>(
          value: ref.watch(teacherCoursesProvider),
          onRetry: () => ref.invalidate(teacherCoursesProvider),
          empty: 'No tienes cursos asignados.',
          item: (c) => InfoCard(
            title: c.name,
            lines: [
              '${c.branch} · ${c.classroom}',
              c.schedule,
              'Del ${shortDate(c.start)} al ${shortDate(c.end)} · ${c.enrolled} de ${c.capacity} alumnos',
            ],
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => _Members(c),
            ),
          ),
        ),
      );
}

class _Members extends ConsumerWidget {
  const _Members(this.course);
  final CourseOffer course;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: CardList<CourseMember>(
              value: ref.watch(courseMembersProvider(course.id)),
              onRetry: () => ref.invalidate(courseMembersProvider(course.id)),
              empty: 'Aún no hay alumnos en este curso.',
              item: (m) => InfoCard(
                title: m.name,
                lines: [
                  [m.document, m.phone].where((x) => x.isNotEmpty).join(' · '),
                  m.summary.text,
                ],
              ),
            ),
          ),
        ),
      );
}
