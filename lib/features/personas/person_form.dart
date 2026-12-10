import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/people.dart';
import '../../data/portal.dart' show Json;
import '../../data/providers.dart';
import '../../shared/inputs.dart';

/// Pregunta de sí o no antes de una acción que cambia datos.
Future<bool> confirm(
        BuildContext context, String title, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
              child: const Text('Confirmar')),
        ],
      ),
    ) ??
    false;

/// Alta (person == null) o edición. Devuelve true si se guardó.
Future<bool> showPersonForm(BuildContext context, PersonKind kind,
        {Person? person}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PersonForm(kind, person),
    ) ??
    false;

const _documentTypes = {
  'dni': 'DNI',
  'ce': 'Carné de extranjería',
  'pasaporte': 'Pasaporte',
  'ruc': 'RUC',
};

class _PersonForm extends ConsumerStatefulWidget {
  const _PersonForm(this.kind, this.person);
  final PersonKind kind;
  final Person? person;

  @override
  ConsumerState<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends ConsumerState<_PersonForm> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  late String _documentType = _initial('document_type', 'dni');
  late String _position = _initial('position', 'secre');
  late int? _branch = widget.person?.branchId;
  late bool _hasGuardian = widget.person?.guardian != null;
  bool _busy = false;
  String? _error;

  bool get _editing => widget.person != null;

  String _initial(String key, String fallback) {
    final v = widget.person?.text(key) ?? '';
    return v.isEmpty ? fallback : v;
  }

  TextEditingController _c(String key) => _fields.putIfAbsent(key, () {
        var text = '';
        if (key.startsWith('guardian_')) {
          text = '${widget.person?.guardian?[key.substring(9)] ?? ''}';
        } else if (key != 'password') {
          text = widget.person?.text(key) ?? '';
        }
        if (key == 'birth_date' && text.isNotEmpty) {
          text = dateFmt.format(DateTime.parse(text));
        }
        return TextEditingController(text: text);
      });

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _text(String key, String label,
          {bool required = false,
          String? helper,
          TextInputType? keyboard,
          List<TextInputFormatter>? formatters,
          bool obscure = false,
          String? Function(String)? check}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Tk.s3),
        child: TextFormField(
          controller: _c(key),
          enabled: !_busy,
          obscureText: obscure,
          keyboardType: keyboard,
          inputFormatters: formatters,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
              labelText: required ? '$label *' : label, helperText: helper),
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return required ? 'Campo obligatorio.' : null;
            return check?.call(t);
          },
        ),
      );

  Json _body() {
    String v(String key) => _c(key).text.trim();
    final birth = parseDate(v('birth_date'));
    final kind = widget.kind;
    return {
      'document_type': _documentType,
      'document': v('document'),
      'first_name': v('first_name'),
      'paternal_surname': v('paternal_surname'),
      'maternal_surname': v('maternal_surname'),
      'birth_date': birth?.toIso8601String().substring(0, 10),
      'phone': v('phone'),
      'email': v('email'),
      if (kind == PersonKind.teacher) 'specialty': v('specialty'),
      if (kind == PersonKind.staff) ...{
        'position': _position,
        'branch_id': _position == 'admin' ? null : _branch,
      },
      if (kind != PersonKind.student) ...{
        if (v('username').isNotEmpty) 'username': v('username'),
        if (_c('password').text.isNotEmpty) 'password': _c('password').text,
      },
      if (kind == PersonKind.student) ...{
        // Se envía siempre: con false el servidor quita el apoderado.
        'has_guardian': _hasGuardian,
        if (_hasGuardian)
          for (final k in const [
            'document',
            'first_name',
            'paternal_surname',
            'maternal_surname',
            'phone',
            'email'
          ])
            'guardian_$k': v('guardian_$k'),
      },
    };
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(peopleRepositoryProvider)
          .savePerson(widget.kind, _body(), id: widget.person?.id);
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
    final kind = widget.kind;
    final dni = _documentType == 'dni';
    return AlertDialog(
      title: Text('${_editing ? 'Editar' : 'Nuevo'} ${kind.singular}'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Tk.s2),
                DropdownButtonFormField<String>(
                  initialValue: _documentType,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Tipo de documento'),
                  items: [
                    for (final t in _documentTypes.entries)
                      DropdownMenuItem(value: t.key, child: Text(t.value)),
                  ],
                  onChanged: (v) => setState(() => _documentType = v!),
                ),
                const SizedBox(height: Tk.s3),
                _text('document', 'Número de documento',
                    required: true,
                    helper: _editing
                        ? null
                        : 'Clave inicial si es nuevo.',
                    check: (t) => dni && !RegExp(r'^\d{8}$').hasMatch(t)
                        ? 'El DNI tiene 8 dígitos.'
                        : null),
                _text('first_name', 'Nombres', required: true),
                _text('paternal_surname', 'Apellido paterno', required: true),
                _text('maternal_surname', 'Apellido materno'),
                _text('birth_date', 'Fecha de nacimiento',
                    helper: 'dd/mm/aaaa',
                    keyboard: TextInputType.number,
                    formatters: [DateSlashFormatter()], check: (t) {
                  final d = parseDate(t);
                  return d == null || d.isAfter(DateTime.now())
                      ? 'Fecha no válida.'
                      : null;
                }),
                _text('phone', 'Teléfono', keyboard: TextInputType.phone),
                _text('email', 'Correo',
                    keyboard: TextInputType.emailAddress,
                    check: (t) =>
                        t.contains('@') ? null : 'Correo no válido.'),
                if (kind == PersonKind.teacher)
                  _text('specialty', 'Especialidad'),
                if (kind == PersonKind.staff) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _position,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Cargo *'),
                    items: [
                      for (final p in StaffPosition.values)
                        DropdownMenuItem(
                          value: p == StaffPosition.recepcion
                              ? 'recep'
                              : p.name,
                          child: Text(p.label),
                        ),
                    ],
                    onChanged: (v) => setState(() => _position = v!),
                  ),
                  const SizedBox(height: Tk.s3),
                  if (_position != 'admin') ...[
                    _BranchField(_branch, (v) => _branch = v),
                    const SizedBox(height: Tk.s3),
                  ],
                ],
                if (kind != PersonKind.student) ...[
                  _text('username', 'Usuario',
                      helper: _editing ? null : 'Vacío: se genera solo.',
                      check: (t) =>
                          RegExp(r'^[A-Za-z0-9._-]{3,50}$').hasMatch(t)
                              ? null
                              : 'De 3 a 50 letras, números, punto o guion.'),
                  _text('password', _editing ? 'Nueva contraseña' : 'Contraseña',
                      obscure: true,
                      helper: _editing
                          ? 'Vacío: no cambia.'
                          : 'Vacío: el número de documento.',
                      check: (t) =>
                          t.length < 6 ? 'Mínimo 6 caracteres.' : null),
                ],
                if (kind == PersonKind.student) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tiene apoderado'),
                    value: _hasGuardian,
                    onChanged: (v) => setState(() => _hasGuardian = v),
                  ),
                  if (_hasGuardian) ...[
                    const SizedBox(height: Tk.s2),
                    _text('guardian_document', 'Documento del apoderado',
                        required: true,
                        helper: 'Si ya está registrado, se usan sus datos.'),
                    _text('guardian_first_name', 'Nombres del apoderado'),
                    _text('guardian_paternal_surname', 'Apellido paterno'),
                    _text('guardian_maternal_surname', 'Apellido materno'),
                    _text('guardian_phone', 'Teléfono del apoderado',
                        keyboard: TextInputType.phone),
                    _text('guardian_email', 'Correo del apoderado',
                        keyboard: TextInputType.emailAddress),
                  ],
                ],
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: Tk.danger)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          child: Text(_busy ? 'Guardando…' : 'Guardar'),
        ),
      ],
    );
  }
}

class _BranchField extends ConsumerWidget {
  const _BranchField(this.value, this.onChanged);
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branches = ref.watch(branchesProvider).value ?? const <Branch>[];
    return DropdownButtonFormField<int>(
      key: ValueKey(branches.length),
      initialValue: branches.any((b) => b.id == value) ? value : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Sede *'),
      items: [
        for (final b in branches)
          DropdownMenuItem(value: b.id, child: Text(b.name)),
      ],
      onChanged: onChanged,
      validator: (v) => v == null ? 'Elige una sede.' : null,
    );
  }
}
