import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/motion/three_d.dart';
import '../../domain/models.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../shared/widgets/ui.dart';
import '../planning/planning_forms.dart';
import '../onboarding/welcome_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    final n = ref.read(storeProvider.notifier);
    Widget row(IconData icon, String title, String sub, {VoidCallback? onTap, Widget? trailing, Color color = Tone.text}) =>
        ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: onTap,
          leading: IconBubble(icon, color: color == Tone.text ? Tone.muted : color, size: 42),
          title: Text(title, style: tt(context).titleMedium!.copyWith(color: color)),
          subtitle: Text(sub, style: tt(context).bodyMedium),
          trailing: trailing,
        );
    void soon(String what) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what : disponible avec l\'API.')));
    return ScreenScaffold(
      title: 'Profil',
      children: [
        Row(children: [
          Avatar(s.userName, size: 64),
          const SizedBox(width: Space.lg),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.mode == AppMode.demo ? '${s.userName} Koné' : s.userName, style: tt(context).titleLarge),
            Text(AppConfig.apiEnabled ? 'Côte d\'Ivoire · FCFA (XOF) · Français' : 'Mode démonstration', style: tt(context).bodyMedium),
            const SizedBox(height: 4),
            const Tag('Offre gratuite'),
          ]),
        ]),
        const SectionHeader('Synchronisation'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
          child: Column(children: [
            row(
              s.online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
              s.online ? 'En ligne' : 'Hors ligne',
              s.queue.isEmpty ? 'Tout est synchronisé' : '${s.queue.length} opération(s) en attente, conservées sur l\'appareil',
              color: s.online ? Tone.lime : Tone.warn,
              trailing: Switch(
                value: s.online,
                onChanged: n.setOnline,
                activeThumbColor: Tone.onLime,
                activeTrackColor: Tone.lime,
              ),
            ),
            row(
              Icons.sync_rounded,
              s.syncing ? 'Synchronisation…' : 'Synchroniser maintenant',
              s.syncMessage ?? (s.mode == AppMode.connected ? 'Au lancement, au retour dans l\'app et après chaque saisie' : 'Mode démonstration (sans serveur)'),
              onTap: s.online && !s.syncing ? n.syncNow : null,
            ),
          ]),
        ),
        if (s.needsDecision.isNotEmpty) ...[
          const SectionHeader('À vérifier'),
          for (final op in s.needsDecision)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Panel(
                color: Tone.warn.withValues(alpha: 0.10),
                padding: const EdgeInsets.all(Space.lg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.txs.where((t) => t.id == op.recordId).firstOrNull?.label ??
                      switch (op.entity) {
                        'goal' => 'Objectif',
                        'contribution' => 'Versement sur un objectif',
                        'budget' => 'Budget du mois',
                        'debt' => 'Dette',
                        _ => 'Opération',
                      },
                      style: tt(context).titleMedium),
                  Text(op.state == SyncState.conflict
                      ? 'Modifiée sur un autre appareil. Quelle version garder ?'
                      : 'Refusée par le serveur : ${op.error ?? 'erreur inconnue'}', style: tt(context).bodyMedium),
                  const SizedBox(height: Space.md),
                  Row(children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => n.resolve(op.opId, keepMine: false),
                        child: Text(op.state == SyncState.conflict ? 'Version du serveur' : 'Abandonner'),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                        onPressed: () => n.resolve(op.opId, keepMine: true),
                        child: Text(op.state == SyncState.conflict ? 'Garder la mienne' : 'Réessayer'),
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
        ],
        const SectionHeader('Mes données'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
          child: Column(children: [
            //Modifer mes données (nom d'utilisateur, mot de passe, email, etc.) : pas encore implémenté  
            row(Icons.person_outline_rounded, 'Modifier mes données', 'Nom, email, mot de passe', onTap: () => showEditProfile(context)),
            row(Icons.download_outlined, 'Exporter mes données', 'CSV, XLSX ou PDF', onTap: () => soon('Export')),
            row(Icons.tune_rounded, 'Répartition 50/30/20', 'Besoins, envies, épargne', onTap: () => showEditSplit(context)),
            row(Icons.delete_outline_rounded, 'Demander la suppression', 'Traitée par nos équipes',
                color: Tone.danger, onTap: () => soon('Suppression')),
          ]),
        ),
        const SizedBox(height: Space.xl),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            foregroundColor: Tone.text,
            side: const BorderSide(color: Tone.line),
            shape: const StadiumBorder(),
          ),
          onPressed: () async {
            if (s.queue.isNotEmpty) {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Opérations non synchronisées'),
                  content: Text('${s.queue.length} opération(s) ne sont pas encore sur le serveur et seront perdues.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Me déconnecter')),
                  ],
                ),
              );
              if (ok != true) return;
            }
            await n.logout();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(DoorRoute(const WelcomeScreen()), (_) => false);
          },
          child: const Text('Se déconnecter'),
        ),
      ],
    );
  }
}
