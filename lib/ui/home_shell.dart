import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../theme/app_theme.dart';
import 'dashboard_page.dart';
import 'expenses_page.dart';
import 'insights_page.dart';
import 'ledger_page.dart';
import 'settings_page.dart';

/// Bottom-navigation host. Keeps each tab's scroll position alive.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardPage(
            onOpenExpenses: () => _go(1),
            onOpenLedger: () => _go(2),
            onOpenInsights: () => _go(3),
          ),
          const ExpensesPage(),
          const LedgerPage(),
          const InsightsPage(),
          const SettingsPage(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.statement.strongLine)),
        ),
        child: NavigationBar(
          height: 72,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          indicatorShape: _NavUnderline(
            // Just clear of the label, whose size follows the text setting up to
            // the 1.3 the bar itself caps it at.
            drop:
                7 +
                MediaQuery.textScalerOf(
                      context,
                    ).clamp(maxScaleFactor: 1.3).scale(12.5) *
                    1.3,
          ),
          selectedIndex: _index,
          onDestinationSelected: _go,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              label: 'Expenses',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              label: 'Friends',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              label: 'Insights',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

/// The selected tab's mark: a short line under its label.
///
/// The bar only offers to paint something behind the icon, so this takes that
/// box and draws below it instead.
class _NavUnderline extends ShapeBorder {
  const _NavUnderline({required this.drop});

  /// How far below the icon's box the line sits.
  final double drop;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(
        Rect.fromCenter(
          center: Offset(rect.center.dx, rect.bottom + drop),
          width: 28,
          height: 2,
        ),
      );

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}
