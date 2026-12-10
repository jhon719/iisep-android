import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';
import 'common.dart';

/// Cambia el curso o la nota de una preinscripción. Se cierra con `true` al
/// guardar; los rechazos del servidor se muestran sin cerrar.
class EditEnrollmentDialog extends ConsumerStatefulWidget {
  const EditEnrollmentDialog(this.enrollment,
      {super.key, required this.asGuardian});
  final PortalEnrollment enrollment;
  final bool asGuardian;

  @override
  ConsumerState<EditEnrollmentDialog> createState() =>
      _EditEnrollmentDialogState();
}

class _EditEnrollmentDialogState extends ConsumerState<EditEnrollmentDialog> {
  late final _notes = TextEditingController(text: widget.enrollment.notes);
  CourseOffer? _target; // null = seguir en el mismo curso
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final e = widget.enrollment;
    final notes = _notes.text.trim();
    final changed = notes != e.notes.trim();
    if (_target == null && !changed) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(portalRepositoryProvider).updatePreEnrollment(e.id,
          asGuardian: widget.asGuardian,
          courseId: _target?.id,
          notes: changed ? notes : null);
      if (mounted) Navigator.pop(context, true);
    } catch (err) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$err';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.enrollment;
    final courses = ref.watch(availableCoursesProvider);
    final options = [
      for (final c in courses.value ?? const <CourseOffer>[])
        if (c.id != e.courseId && !c.full) c
    ];
    final t = _target;
    return AlertDialog(
      title: const Text('Cambiar preinscripción'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Tk.s1),
              if (courses.isLoading)
                const LinearProgressIndicator()
              else if (courses.hasError)
                const Text('No se pudo cargar la lista de cursos.')
              else
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: t?.id ?? 0,
                  decoration: const InputDecoration(labelText: 'Curso'),
                  items: [
                    DropdownMenuItem(
                        value: 0,
                        child: Text(e.name, overflow: TextOverflow.ellipsis)),
                    for (final c in options)
                      DropdownMenuItem(
                          value: c.id,
                          child: Text('${c.name} · ${c.branch}',
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: _busy
                      ? null
                      : (id) => setState(() => _target =
                          options.where((c) => c.id == id).firstOrNull),
                ),
              const SizedBox(height: Tk.s2),
              Text(
                  t == null
                      ? '${e.branch} · ${e.schedule}'
                      : '${t.branch} · ${t.schedule}\n'
                          'Del ${shortDate(t.start)} al ${shortDate(t.end)}',
                  style: const TextStyle(fontSize: 13, color: Tk.inkMute)),
              const SizedBox(height: Tk.s3),
              TextField(
                controller: _notes,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                    labelText: 'Nota para secretaría', counterText: ''),
              ),
              if (_error != null) ...[
                const SizedBox(height: Tk.s2),
                Text(_error!, style: const TextStyle(color: Tk.danger)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Volver')),
        FilledButton(
            onPressed: _busy ? null : _save, child: const Text('Guardar')),
      ],
    );
  }
}
