import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import 'common.dart';
import 'contact_card.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(portalRepositoryProvider)
          .changePassword(_current.text, _next.text);
      _current.clear();
      _next.clear();
      _repeat.clear();
      if (mounted) snack(context, 'Contraseña actualizada.');
    } catch (e) {
      if (mounted) snack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(TextEditingController c, String label,
          String? Function(String) check) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Tk.s3),
        child: TextFormField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(labelText: label),
          validator: (v) => check(v ?? ''),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user!;
    return PageFrame(
      title: 'Mi cuenta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoCard(
            title: user.fullName,
            lines: ['Usuario: ${user.username}', user.role.label],
          ),
          if (!isDemo) ...[
            const ContactCard(),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Tk.s4),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Cambiar contraseña',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Tk.ink)),
                      const SizedBox(height: Tk.s3),
                      _field(
                          _current,
                          'Contraseña actual',
                          (v) => v.isEmpty
                              ? 'Escribe tu contraseña actual'
                              : null),
                      _field(_next, 'Contraseña nueva',
                          (v) => v.length < 8 ? 'Mínimo 8 caracteres' : null),
                      _field(_repeat, 'Repite la nueva',
                          (v) => v != _next.text ? 'No coincide' : null),
                      FilledButton(
                        onPressed: _busy ? null : _save,
                        child: const Text('Guardar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
