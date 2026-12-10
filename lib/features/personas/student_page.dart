import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/people.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import '../portal/common.dart';
import 'person_form.dart';

final _studentProvider = FutureProvider.autoDispose.family(
    (ref, int id) => ref.watch(peopleRepositoryProvider).student(id));

/// Ficha del alumno: datos, apoderado y carreras.
class StudentPage extends ConsumerWidget {
  const StudentPage(this.id, this.name, {super.key});
  final int id;
  final String name;

  Future<void> _run(BuildContext context, WidgetRef ref,
      Future<void> Function() action) async {
    try {
      await action();
      ref.invalidate(_studentProvider(id));
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  Future<void> _deactivate(BuildContext context, WidgetRef ref) async {
    if (!await confirm(context, 'Dar de baja', '¿Dar de baja a $name?')) return;
    try {
      await ref
          .read(peopleRepositoryProvider)
          .deactivatePerson(PersonKind.student, id);
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();
    final repo = ref.watch(peopleRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(Tk.s4),
        child: AsyncBody<Person>(
          value: ref.watch(_studentProvider(id)),
          onRetry: () => ref.invalidate(_studentProvider(id)),
          builder: (p) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoCard(title: 'Datos', lines: [
                'Documento: ${p.document}',
                'Usuario: ${p.text('username')}',
                if (p.text('phone').isNotEmpty) 'Teléfono: ${p.text('phone')}',
                p.text('email'),
                if (p.guardian != null)
                  'Apoderado: ${p.guardian!['full_name']} (${p.guardian!['document']})',
              ]),
              if (user.canEditPeople(PersonKind.student))
                OutlinedButton(
                  onPressed: () async {
                    if (await showPersonForm(context, PersonKind.student,
                        person: p)) {
                      ref.invalidate(_studentProvider(id));
                    }
                  },
                  child: const Text('Editar datos'),
                ),
              const SizedBox(height: Tk.s5),
              const Text('Carreras',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: Tk.s3),
              if (p.careers.isEmpty)
                const EmptyState('No está admitido en ninguna carrera.'),
              for (final c in p.careers)
                InfoCard(
                  title: c.career,
                  pill: Pill(c.status.label),
                  lines: [
                    c.branch,
                    if (c.admission != null)
                      'Admitido el ${shortDate(c.admission)} ${c.admission!.year}',
                  ],
                  footer: user.canEditCareerRecord(c)
                      ? Wrap(
                          spacing: Tk.s2,
                          children: [
                            PopupMenuButton<CareerStatus>(
                              onSelected: (s) => _run(context, ref,
                                  () => repo.setCareerStatus(c.id, s)),
                              itemBuilder: (_) => [
                                for (final s in user.careerStatuses)
                                  if (s != c.status)
                                    PopupMenuItem(
                                        value: s, child: Text(s.label)),
                              ],
                              child: const Padding(
                                padding: EdgeInsets.all(Tk.s2),
                                child: Text('Cambiar estado'),
                              ),
                            ),
                            if (user.isGlobalAdmin)
                              TextButton(
                                onPressed: () async {
                                  if (await confirm(context, 'Anular admisión',
                                          '¿Anular la admisión a ${c.career}?') &&
                                      context.mounted) {
                                    await _run(context, ref,
                                        () => repo.deleteStudentCareer(c.id));
                                  }
                                },
                                child: const Text('Anular'),
                              ),
                          ],
                        )
                      : null,
                ),
              if (user.hasLevel(2))
                OutlinedButton.icon(
                  onPressed: () async {
                    if (await showDialog<bool>(
                            context: context,
                            builder: (_) => _AdmitDialog(id)) ??
                        false) {
                      ref.invalidate(_studentProvider(id));
                    }
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Admitir en una carrera'),
                ),
              if (user.canDeactivate(PersonKind.student)) ...[
                const SizedBox(height: Tk.s5),
                TextButton(
                  onPressed: () => _deactivate(context, ref),
                  child: const Text('Dar de baja al alumno',
                      style: TextStyle(color: Tk.danger)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AdmitDialog extends ConsumerStatefulWidget {
  const _AdmitDialog(this.studentId);
  final int studentId;

  @override
  ConsumerState<_AdmitDialog> createState() => _AdmitDialogState();
}

class _AdmitDialogState extends ConsumerState<_AdmitDialog> {
  int? _branch;
  Career? _career;
  bool _busy = false;
  String? _error;

  Future<void> _save(int branchId) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(peopleRepositoryProvider).admitToCareer(
          studentId: widget.studentId,
          careerId: _career!.id,
          branchId: branchId,
          status: CareerStatus.activo);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user!;
    final branch = user.branchId ?? _branch;
    final careers = ref.watch(careersProvider).value ?? const <Career>[];
    final offered = [
      for (final c in careers)
        if (branch != null && c.branchIds.contains(branch)) c
    ];
    return AlertDialog(
      title: const Text('Admitir en una carrera'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (user.isGlobal) ...[
              DropdownButtonFormField<int>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sede'),
                items: [
                  for (final b in ref.watch(branchesProvider).value ??
                      const <Branch>[])
                    DropdownMenuItem(value: b.id, child: Text(b.name)),
                ],
                onChanged: (v) => setState(() {
                  _branch = v;
                  _career = null;
                }),
              ),
              const SizedBox(height: Tk.s3),
            ],
            DropdownButtonFormField<Career>(
              key: ValueKey(branch),
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Carrera',
                helperText: branch != null && offered.isEmpty
                    ? 'No hay carreras en esa sede.'
                    : null,
              ),
              items: [
                for (final c in offered)
                  DropdownMenuItem(value: c, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _career = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: Tk.s3),
              Text(_error!, style: const TextStyle(color: Tk.danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: _busy || _career == null ? null : () => _save(branch!),
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          child: const Text('Admitir'),
        ),
      ],
    );
  }
}
