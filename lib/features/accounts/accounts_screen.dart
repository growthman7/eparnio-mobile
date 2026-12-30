import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money.dart';
import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../../data/store.dart';
import '../../domain/models.dart';
import '../../shared/widgets/ui.dart';
import '../transactions/add_transaction_sheet.dart';
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(storeProvider);
    return ScreenScaffold(
      title: 'Comptes',
      // action: RoundButton(icon: Icons.add_rounded, label: 'Nouveau compte', onTap: () => showNewAccount(context)),
      action: Row(mainAxisSize: MainAxisSize.min, children: [
        RoundButton(
          icon: Icons.swap_horiz_rounded,
          label: 'Transférer',
          onTap: () => showAddTransaction(context, kind: TxKind.transfer),
        ),
        const SizedBox(width: Space.sm),
        RoundButton(icon: Icons.add_rounded, label: 'Nouveau compte', onTap: () => showNewAccount(context)),
      ]),
      children: [
        Text('Solde réel total', style: tt(context).labelMedium),
        Text(fcfa(s.realTotal), style: tt(context).displayMedium),
        const SizedBox(height: Space.xl),
        for (final (i, a) in s.accounts.where((a) => !a.archived).indexed)
          FlipIn(
            key: ValueKey(a.id),
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: _FlipAccount(account: a, state: s),
            ),
          ),
      ],
    );
  }
}

/// Tap to flip the card in 3D and see the account's details on the back.
class _FlipAccount extends ConsumerStatefulWidget {
  const _FlipAccount({required this.account, required this.state});
  final Account account;
  final AppState state;
  @override
  ConsumerState<_FlipAccount> createState() => _FlipAccountState();
}

class _FlipAccountState extends ConsumerState<_FlipAccount> {
  bool _back = false; 
  
  void _confirmDelete(Account a, bool? back) {
    final notifier = ref.read(storeProvider.notifier);
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer le compte', style: TextStyle(color: Colors.white)),
        content: const Text('Êtes-vous sûr de vouloir supprimer ce compte ?'),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          Center(
            child:  TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            )
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              notifier.deleteAccount(a.id);
              if (back == true) setState(() => _back = false);
            },
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    final txs = widget.state.txs.where((t) => t.accountId == a.id || t.toAccountId == a.id).toList();
    final planned = txs.where((t) => !t.isConfirmed).length;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _back ? 1 : 0),
      duration: const Duration(milliseconds: 650),
      curve: Motion.outExpo,
      builder: (context, t, _) {
        final showBack = t > 0.5;
        return Transform(
          alignment: Alignment.center,
          transform: perspective(0.0015)..rotateX(t * 3.1416),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()..rotateX(showBack ? 3.1416 : 0),
            child: Panel(
              onTap: () => setState(() => _back = !_back),
              color: showBack ? Tone.surfaceHigh : Tone.surface,
              child: SizedBox(
                height: 96,
                child: showBack
                    ? 
                    Row(children : [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Solde initial ${fcfa(a.initialBalance)}', style: tt(context).bodyLarge),
                          Text('${txs.length} opérations · $planned prévue(s)', style: tt(context).bodyMedium),
                          Text('Devise ${a.currency}${a.protectedReserve ? ' · réserve protégée' : ''}', style: tt(context).bodyMedium),
                          const Spacer(),
                          Text('Touchez pour revenir', style: tt(context).labelSmall),
                        ]),
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end, 
                        children: [
                          RoundButton(
                            icon: Icons.delete_rounded,
                            label: 'Supprimer',
                            onTap: () => _confirmDelete(a, _back),
                          ),
                        ],
                      ),
                    ])
                    : Row(children: [
                        IconBubble(a.type.icon, color: a.color, size: 52),
                        const SizedBox(width: Space.lg),
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(a.name, style: tt(context).titleMedium),
                            Text(a.type.label, style: tt(context).labelMedium),
                          ]),
                        ),
                        Text(fcfa(widget.state.balanceOf(a)), style: tt(context).titleLarge),
                      ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<void> showNewAccount(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _NewAccountSheet(),
);

/// Common operators and banks in Côte d'Ivoire; picking one names the account. Entries stay manual.
const _providers = {
  AccountType.mobileMoney: ['Wave', 'Orange Money', 'MTN MoMo', 'Moov Money', 'Djamo'],
  AccountType.bank: ['SGCI', 'Ecobank', 'NSIA Banque', 'BICICI', 'Banque Atlantique', 'Coris Bank', 'BOA', 'UBA', 'SIB'],
};

class _NewAccountSheet extends ConsumerStatefulWidget {
  const _NewAccountSheet();
  @override
  ConsumerState<_NewAccountSheet> createState() => _NewAccountSheetState();
}

class _NewAccountSheetState extends ConsumerState<_NewAccountSheet> {
  final _name = TextEditingController();
  final _initial = TextEditingController();
  AccountType _type = AccountType.mobileMoney;
  bool _reserve = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _initial.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return setState(() => _error = 'Donnez un nom au compte.');
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await ref.read(storeProvider.notifier).createAccount(
          name: _name.text.trim(),
          type: _type,
          initial: parseAmount(_initial.text) ?? 0,
          protectedReserve: _reserve,
        );
    if (!mounted) return;
    if (err != null) {
      return setState(() {
        _busy = false;
        _error = err;
      });
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xxl + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Nouveau compte', style: tt(context).titleLarge),
          const SizedBox(height: Space.lg),
          Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
            for (final t in AccountType.values)
              ChoiceChip(
                label: Text(t.label),
                avatar: Icon(t.icon, size: 18, color: _type == t ? Tone.onLime : Tone.muted),
                selected: _type == t,
                onSelected: (_) => setState(() {
                  if (_providers.values.any((l) => l.contains(_name.text))) _name.clear();
                  _type = t;
                }),
                showCheckmark: false,
                backgroundColor: Tone.surfaceHigh,
                selectedColor: Tone.lime,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                labelStyle: TextStyle(fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: _type == t ? Tone.onLime : Tone.text),
              ),
          ]),
          if (_providers[_type] case final names?) ...[
            const SizedBox(height: Space.lg),
            Text(_type == AccountType.bank ? 'Votre banque' : 'Votre opérateur', style: tt(context).labelMedium),
            const SizedBox(height: Space.sm),
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              for (final p in names)
                ChoiceChip(
                  label: Text(p),
                  selected: _name.text == p,
                  onSelected: (_) => setState(() => _name.text = p),
                  showCheckmark: false,
                  backgroundColor: Tone.surfaceHigh,
                  selectedColor: Tone.lime,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(
                      fontFamily: 'Manrope', fontWeight: FontWeight.w700, color: _name.text == p ? Tone.onLime : Tone.text),
                ),
            ]),
          ],
          const SizedBox(height: Space.lg),
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Nom (ou choisissez ci-dessus)'),
          ),
          const SizedBox(height: Space.md),
          TextField(
            controller: _initial,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Solde actuel', suffixText: 'FCFA'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _reserve,
            onChanged: (v) => setState(() => _reserve = v),
            activeThumbColor: Tone.onLime,
            activeTrackColor: Tone.lime,
            title: Text('Réserve protégée', style: tt(context).titleMedium),
            subtitle: Text('Fonds d\'urgence : exclu des sommes mobilisables.', style: tt(context).bodyMedium),
          ),
          if (_error != null) Text(_error!, style: tt(context).bodyMedium!.copyWith(color: Tone.danger)),
          const SizedBox(height: Space.md),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Créer le compte')),
        ]),
      );
}
