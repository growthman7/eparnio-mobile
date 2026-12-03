import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../data/api/api_client.dart';
import '../../data/store.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/ui.dart';
import '../shell/home_shell.dart';
import 'onboarding_screen.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, required this.signUp});
  final bool signUp;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _hidden = true, _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (AppConfig.apiEnabled) {
      // POST /api/v1/auth/{register|login}/ — tokens go to Keychain / Keystore, never the password.
      final store = ref.read(storeProvider.notifier);
      try {
        if (widget.signUp) {
          await store.register(email: _email.text.trim().toLowerCase(), password: _password.text, name: _name.text.trim());
        } else {
          await store.login(email: _email.text.trim().toLowerCase(), password: _password.text);
        }
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = e.status == 401 ? 'E-mail ou mot de passe incorrect.' : e.message;
        });
        return;
      }
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (!mounted) return;
    final next = widget.signUp ? const OnboardingScreen() : const HomeShell();
    Navigator.of(context).pushAndRemoveUntil(DoorRoute(next), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final up = widget.signUp;
    return ScreenScaffold(
      title: up ? 'Créer un compte' : 'Connexion',
      children: [
        Text(
          up ? 'Quelques secondes, puis on configure vos finances ensemble.' : 'Content de vous revoir.',
          style: tt(context).bodyLarge!.copyWith(color: Tone.muted),
        ),
        const SizedBox(height: Space.xxl),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(children: [
              if (up) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  decoration: const InputDecoration(labelText: 'Prénom et nom'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Indiquez votre nom.' : null,
                ),
                const SizedBox(height: Space.md),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-mail'),
                validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
                    ? null
                    : 'Cet e-mail ne semble pas valide.',
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _password,
                obscureText: _hidden,
                autofillHints: [up ? AutofillHints.newPassword : AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  helperText: up ? '8 caractères minimum' : null,
                  suffixIcon: IconButton(
                    tooltip: _hidden ? 'Afficher' : 'Masquer',
                    icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
                ),
                validator: (v) => (v ?? '').length < 8 ? 'Au moins 8 caractères.' : null,
              ),
            ]),
          ),
        ),
        if (!up)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: () {}, child: const Text('Mot de passe oublié ?')),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Text(_error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
          ),
        const SizedBox(height: Space.xl),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Tone.lime))
              : Text(up ? 'Continuer' : 'Se connecter'),
        ),
        const SizedBox(height: Space.lg),
        Row(children: [
          const Icon(Icons.lock_outline_rounded, size: 16, color: Tone.faint),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                AppConfig.apiEnabled
                    ? 'Connexion chiffrée. Votre mot de passe n\'est jamais enregistré sur l\'appareil.'
                    : 'Mode démonstration : vos données restent sur cet appareil.',
                style: tt(context).labelMedium!.copyWith(color: Tone.faint)),
          ),
        ]),
      ],
    );
  }
}
