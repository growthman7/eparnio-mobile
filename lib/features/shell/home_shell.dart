import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/store.dart';

import '../../core/motion/three_d.dart';
import '../../core/theme/tokens.dart';
import '../dashboard/dashboard_screen.dart';
import '../goals/goals_screen.dart';
import '../planning/tools_screen.dart';
import '../transactions/add_transaction_sheet.dart';
import '../transactions/transactions_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Background work is limited on mobile: sync opportunistically when the user comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) ref.read(storeProvider.notifier).syncNow();
  }

  late int _tab = widget.initialTab;
  late int _prev = widget.initialTab;

  void go(int i) => setState(() {
        _prev = _tab;
        _tab = i;
      });

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(onOpenTab: go),
      const TransactionsScreen(),
      const GoalsScreen(),
      const ToolsScreen(),
    ];
    final forward = _tab >= _prev;
    return Scaffold(
      extendBody: true,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 520),
        switchInCurve: Motion.outExpo,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) {
          final incoming = child.key == ValueKey(_tab);
          return AnimatedBuilder(
            animation: anim,
            builder: (context, c) {
              if (reduceMotion(context)) return Opacity(opacity: anim.value, child: c);
              // Tabs sit on the faces of a cube: the new one rotates in, the old one away.
              final dir = (forward ? 1 : -1) * (incoming ? 1 : -1);
              final angle = (1 - anim.value) * 0.9 * dir;
              return Opacity(
                opacity: anim.value,
                child: Transform(
                  alignment: angle > 0 ? Alignment.centerLeft : Alignment.centerRight,
                  transform: perspective(0.0011)..rotateY(-angle),
                  child: c,
                ),
              );
            },
            child: child,
          );
        },
        child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
      ),
      bottomNavigationBar: _NavBar(
        index: _tab,
        onTap: go,
        onAdd: () => showAddTransaction(context),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap, required this.onAdd});
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  static const _items = [
    (Icons.home_rounded, Icons.home_outlined, 'Accueil'),
    (Icons.receipt_long_rounded, Icons.receipt_long_outlined, 'Opérations'),
    (Icons.savings_rounded, Icons.savings_outlined, 'Objectifs'),
    (Icons.grid_view_rounded, Icons.grid_view_outlined, 'Outils'),
  ];

  @override
  Widget build(BuildContext context) {
    Widget item(int i) {
      final (on, off, label) = _items[i];
      final selected = i == index;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          label: label,
          child: InkResponse(
            onTap: () => onTap(i),
            radius: 32,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Icon flips around Y when it becomes active.
              TweenAnimationBuilder<double>(
                key: ValueKey('$i-$selected'),
                tween: Tween(begin: selected ? 0 : 1, end: 1),
                duration: const Duration(milliseconds: 560),
                curve: Motion.outExpo,
                builder: (context, t, child) => Transform(
                  alignment: Alignment.center,
                  transform: perspective(0.004)..rotateY((1 - t) * 3.1416 * 2),
                  child: child,
                ),
                child: Icon(selected ? on : off, color: selected ? Tone.lime : Tone.muted, size: 25),
              ),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? Tone.text : Tone.faint)),
            ]),
          ),
        ),
      );
    }

    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
      child: Container(
        height: 74,
        decoration: BoxDecoration(
          color: const Color(0xF2181A12),
          borderRadius: BorderRadius.circular(Radii.chip),
          border: Border.all(color: Tone.line),
          boxShadow: const [BoxShadow(color: Color(0xAA000000), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: Row(children: [
          item(0),
          item(1),
          Semantics(
            button: true,
            label: 'Ajouter une opération',
            child: GestureDetector(
              onTap: onAdd,
              child: Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(
                  color: Tone.lime,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x55C6F432), blurRadius: 18, offset: Offset(0, 6))],
                ),
                child: const Icon(Icons.add_rounded, color: Tone.onLime, size: 30),
              ),
            ),
          ),
          item(2),
          item(3),
        ]),
      ),
    );
  }
}
