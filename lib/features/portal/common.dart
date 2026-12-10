import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';

// Los datos de los portales se piden de nuevo cada vez que se abre la pantalla.
final teacherCoursesProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(portalRepositoryProvider).teacherCourses());
final courseMembersProvider = FutureProvider.autoDispose.family((ref, int id) =>
    ref.watch(portalRepositoryProvider).teacherCourseMembers(id));
final myCoursesProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(portalRepositoryProvider).myCourses());
final myAttendancesProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(portalRepositoryProvider).myAttendances());
final wardsProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(portalRepositoryProvider).wards());
final wardCoursesProvider = FutureProvider.autoDispose.family(
    (ref, int id) => ref.watch(portalRepositoryProvider).wardCourses(id));
final wardAttendancesProvider = FutureProvider.autoDispose.family(
    (ref, int id) => ref.watch(portalRepositoryProvider).wardAttendances(id));
final availableCoursesProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(portalRepositoryProvider).availableCourses());

final contactDataProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(portalRepositoryProvider).contactData());

String shortDate(DateTime? d) =>
    d == null ? '' : DateFormat('d MMM', 'es').format(d);

void snack(BuildContext context, String message) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(message)));

(Color, Color) statusColors(AttendanceStatus s) => switch (s) {
      AttendanceStatus.presente => (Tk.primary, Tk.primarySoft),
      AttendanceStatus.tardanza => (Tk.warn, Tk.warnSoft),
      AttendanceStatus.falta => (Tk.danger, Tk.dangerSoft),
      AttendanceStatus.justificado => (Tk.info, Tk.infoSoft),
    };

/// Tarjeta con título, líneas de detalle y un pie opcional.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.title,
    this.lines = const [],
    this.pill,
    this.footer,
    this.onTap,
  });

  final String title;
  final List<String> lines;
  final Widget? pill;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: Tk.s3),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Tk.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(title,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Tk.ink)),
                    ),
                    if (pill != null) ...[const SizedBox(width: Tk.s2), pill!],
                  ],
                ),
                for (final l in lines.where((l) => l.isNotEmpty)) ...[
                  const SizedBox(height: Tk.s1),
                  Text(l,
                      style: const TextStyle(fontSize: 13, color: Tk.inkMute)),
                ],
                if (footer != null) ...[const SizedBox(height: Tk.s3), footer!],
              ],
            ),
          ),
        ),
      );
}

/// Lista de tarjetas con carga, error y estado vacío.
class CardList<T> extends StatelessWidget {
  const CardList({
    super.key,
    required this.value,
    required this.onRetry,
    required this.empty,
    required this.item,
  });

  final AsyncValue<List<T>> value;
  final VoidCallback onRetry;
  final String empty;
  final Widget Function(T) item;

  @override
  Widget build(BuildContext context) => AsyncBody<List<T>>(
        value: value,
        onRetry: onRetry,
        builder: (list) => list.isEmpty
            ? EmptyState(empty)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final x in list) item(x)],
              ),
      );
}

class HistoryList extends StatelessWidget {
  const HistoryList(this.history, {super.key});
  final AttendanceHistory history;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoCard(title: 'Resumen', lines: [history.summary.text]),
          for (final r in history.records)
            InfoCard(
              title: r.course,
              lines: [
                [shortDate(r.date), r.time]
                    .where((x) => x.isNotEmpty)
                    .join(' · '),
                r.notes,
              ],
              pill: Pill(r.status.label,
                  fg: statusColors(r.status).$1,
                  bg: statusColors(r.status).$2),
            ),
        ],
      );
}
