import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/people.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';

/// Busca por documento a un alumno de otra apertura para sumarlo a esta clase.
/// Devuelve la fila a añadir; se guarda junto con el resto de la lista.
Future<SessionStudent?> showCrossDialog(BuildContext context,
        {required bool teacher,
        required DateTime date,
        required int courseId,
        required Set<int> listed}) =>
    showDialog<SessionStudent>(
      context: context,
      builder: (_) => _CrossDialog(teacher, date, courseId, listed),
    );

class _CrossDialog extends ConsumerStatefulWidget {
  const _CrossDialog(this.teacher, this.date, this.courseId, this.listed);
  final bool teacher;
  final DateTime date;
  final int courseId;
  final Set<int> listed;

  @override
  ConsumerState<_CrossDialog> createState() => _CrossDialogState();
}

class _CrossDialogState extends ConsumerState<_CrossDialog> {
  final _doc = TextEditingController();
  CrossStudent? _found;
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _doc.dispose();
    super.dispose();
  }

  List<({int id, String label})> _origins(CrossStudent s) =>
      [for (final c in s.courses) if (c.id != widget.courseId) c];

  Future<void> _search() async {
    final doc = _doc.text.trim();
    if (doc.length < 6) {
      setState(() => _message = 'Escribe el documento completo.');
      return;
    }
    setState(() {
      _busy = true;
      _found = null;
      _message = null;
    });
    CrossStudent? found;
    String? message;
    try {
      found = await ref.read(peopleRepositoryProvider).findForAttendance(doc,
          teacher: widget.teacher, date: widget.date);
      if (found == null) {
        message = 'No hay un alumno con ese documento.';
      } else if (widget.listed.contains(found.studentId)) {
        message = '${found.name} ya está en la lista.';
        found = null;
      } else if (_origins(found).isEmpty) {
        message = '${found.name} no tiene matrícula vigente en otra clase.';
        found = null;
      }
    } catch (e) {
      message = '$e';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _found = found;
      _message = message;
    });
  }

  void _add(int origin) => Navigator.pop(
      context,
      SessionStudent(
        studentId: _found!.studentId,
        name: _found!.name,
        document: _found!.document,
        status: AttendanceStatus.presente,
        originCourseId: origin,
      ));

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Alumno de otra clase'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _doc,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [LengthLimitingTextInputFormatter(20)],
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    labelText: 'DNI o documento',
                    suffixIcon: IconButton(
                      tooltip: 'Buscar',
                      onPressed: _busy ? null : _search,
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(height: Tk.s3),
                if (_busy) const LinearProgressIndicator(),
                if (_message != null) Text(_message!),
                if (_found != null) ...[
                  Text(_found!.name,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: Tk.s2),
                  const Text('Toca su clase de origen:'),
                  for (final c in _origins(_found!))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(c.label),
                      trailing: const Icon(Icons.add),
                      onTap: () => _add(c.id),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
        ],
      );
}
