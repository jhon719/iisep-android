import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/portal.dart';
import '../../data/providers.dart';
import '../../shared/inputs.dart';
import '../../shared/widgets.dart';
import 'common.dart';

/// «Mis datos» de la pantalla Mi cuenta: correo, teléfono y nacimiento.
class ContactCard extends ConsumerWidget {
  const ContactCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody<ContactData>(
        value: ref.watch(contactDataProvider),
        onRetry: () => ref.invalidate(contactDataProvider),
        builder: _ContactForm.new,
      );
}

class _ContactForm extends ConsumerStatefulWidget {
  const _ContactForm(this.data);
  final ContactData data;

  @override
  ConsumerState<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<_ContactForm> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.data.email);
  late final _phone = TextEditingController(text: widget.data.phone);
  late final _birth = TextEditingController(
      text: widget.data.birthDate == null
          ? ''
          : dateFmt.format(widget.data.birthDate!));
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _phone.dispose();
    _birth.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref.read(portalRepositoryProvider).updateContactData(ContactData(
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            birthDate: parseDate(_birth.text),
          ));
      if (mounted) snack(context, 'Datos guardados.');
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String? _checkEmail(String? v) {
    final t = (v ?? '').trim();
    return t.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(t)
        ? null
        : 'Correo no válido';
  }

  static String? _checkBirth(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final d = parseDate(t);
    if (d == null || d.year < 1900) return 'Usa dd/mm/aaaa';
    return d.isAfter(DateTime.now()) ? 'No puede ser una fecha futura' : null;
  }

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: Tk.s3),
        child: Padding(
          padding: const EdgeInsets.all(Tk.s4),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Mis datos',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Tk.ink)),
                const SizedBox(height: Tk.s3),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  maxLength: 255,
                  decoration: const InputDecoration(
                      labelText: 'Correo', counterText: ''),
                  validator: _checkEmail,
                ),
                const SizedBox(height: Tk.s3),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 50,
                  decoration: const InputDecoration(
                      labelText: 'Teléfono', counterText: ''),
                ),
                const SizedBox(height: Tk.s3),
                TextFormField(
                  controller: _birth,
                  keyboardType: TextInputType.number,
                  inputFormatters: [DateSlashFormatter()],
                  decoration: const InputDecoration(
                      labelText: 'Fecha de nacimiento',
                      hintText: 'dd/mm/aaaa'),
                  validator: _checkBirth,
                ),
                const SizedBox(height: Tk.s3),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: const Text('Guardar mis datos'),
                ),
              ],
            ),
          ),
        ),
      );
}
