import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../data/people.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import '../portal/common.dart';
import 'person_form.dart';
import 'student_page.dart';

typedef _Key = ({PersonKind kind, bool inactive});

final _peopleProvider = FutureProvider.autoDispose.family((ref, _Key k) => ref
    .watch(peopleRepositoryProvider)
    .people(k.kind, includeInactive: k.inactive));

/// Alumnos, docentes y personal administrativo.
class PersonasPage extends ConsumerStatefulWidget {
  const PersonasPage({super.key});

  @override
  ConsumerState<PersonasPage> createState() => _PersonasPageState();
}

class _PersonasPageState extends ConsumerState<PersonasPage> {
  PersonKind _kind = PersonKind.student;
  String _query = '';
  bool _inactive = false;

  void _reload() => ref.invalidate(_peopleProvider);

  Future<void> _open(Person p) async {
    final user = ref.read(authProvider).user!;
    if (_kind == PersonKind.student) {
      await Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(builder: (_) => StudentPage(p.id, p.name)));
      _reload();
    } else if (p.active && user.canEditPeople(_kind)) {
      if (await showPersonForm(context, _kind, person: p)) _reload();
    }
  }

  Future<void> _toggle(Person p) async {
    final ok = await confirm(
      context,
      p.active ? 'Dar de baja' : 'Reactivar',
      p.active
          ? '¿Dar de baja a ${p.name}? Su cuenta se conserva.'
          : '¿Reactivar a ${p.name}?',
    );
    if (!ok || !mounted) return;
    final repo = ref.read(peopleRepositoryProvider);
    try {
      p.active
          ? await repo.deactivatePerson(_kind, p.id)
          : await repo.restorePerson(_kind, p.id);
      _reload();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user!;
    if (isDemo) {
      return const PageFrame(
        title: 'Personas',
        child: EmptyState('No disponible en el modo demostración.'),
      );
    }
    final showInactive =
        user.isGlobalAdmin && _kind != PersonKind.student && _inactive;
    final key = (kind: _kind, inactive: showInactive);
    return PageFrame(
      title: 'Personas',
      subtitle: 'Alumnos, docentes y personal',
      actions: [
        if (user.canEditPeople(_kind))
          FilledButton.icon(
            onPressed: () async {
              if (await showPersonForm(context, _kind)) _reload();
            },
            icon: const Icon(Icons.add, size: 18),
            label: Text('Nuevo ${_kind.singular}'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Tk.s2,
            children: [
              for (final k in user.visiblePeople)
                ChoiceChip(
                  label: Text(k.plural),
                  selected: k == _kind,
                  onSelected: (_) => setState(() => _kind = k),
                ),
              if (user.isGlobalAdmin && _kind != PersonKind.student)
                FilterChip(
                  label: const Text('Ver dados de baja'),
                  selected: _inactive,
                  onSelected: (v) => setState(() => _inactive = v),
                ),
            ],
          ),
          const SizedBox(height: Tk.s3),
          SearchField(
            hint: 'Buscar por nombre o documento',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Tk.s3),
          CardList<Person>(
            value: ref.watch(_peopleProvider(key)).whenData((all) => [
                  for (final p in all)
                    if (fold('${p.name} ${p.document}')
                        .contains(fold(_query.trim())))
                      p
                ]),
            onRetry: () => ref.invalidate(_peopleProvider(key)),
            empty: 'Sin resultados.',
            item: (p) => InfoCard(
              title: p.name,
              pill: p.active
                  ? null
                  : const Pill('De baja', fg: Tk.danger, bg: Tk.dangerSoft),
              lines: [
                [p.document, p.text('phone')]
                    .where((x) => x.isNotEmpty)
                    .join(' · '),
                switch (_kind) {
                  PersonKind.student => p.guardian == null
                      ? ''
                      : 'Apoderado: ${p.guardian!['full_name']}',
                  PersonKind.teacher => p.text('specialty'),
                  PersonKind.staff =>
                    '${p.text('position_label')} · ${p.branchId == null ? 'Todas las sedes' : p.text('branch_name')}',
                },
              ],
              // Los alumnos se dan de baja desde su ficha.
              footer: _kind != PersonKind.student && user.canDeactivate(_kind)
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => _toggle(p),
                        child: Text(p.active ? 'Dar de baja' : 'Reactivar'),
                      ),
                    )
                  : null,
              onTap: () => _open(p),
            ),
          ),
        ],
      ),
    );
  }
}
