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
      action: RoundButton(
        icon: Icons.swap_horiz_rounded,
        label: 'Transférer',
        onTap: () => showAddTransaction(context, kind: TxKind.transfer),
      ),
      children: [
        Text('Solde réel total', style: tt(context).labelMedium),
        Text(fcfa(s.realTotal), style: tt(context).displayMedium),
        const SizedBox(height: Space.xl),
        for (final (i, a) in s.accounts.indexed)
          FlipIn(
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
class _FlipAccount extends StatefulWidget {
  const _FlipAccount({required this.account, required this.state});
  final Account account;
  final AppState state;
  @override
  State<_FlipAccount> createState() => _FlipAccountState();
}

class _FlipAccountState extends State<_FlipAccount> {
  bool _back = false;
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
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Solde initial ${fcfa(a.initialBalance)}', style: tt(context).bodyLarge),
                        Text('${txs.length} opérations · $planned prévue(s)', style: tt(context).bodyMedium),
                        Text('Devise ${a.currency}${a.protectedReserve ? ' · réserve protégée' : ''}', style: tt(context).bodyMedium),
                        const Spacer(),
                        Text('Touchez pour revenir', style: tt(context).labelSmall),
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
