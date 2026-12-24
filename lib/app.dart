import 'package:flutter/material.dart';

import 'data/app_state.dart';
import 'theme/app_theme.dart';
import 'ui/home_shell.dart';

class HisabhApp extends StatefulWidget {
  const HisabhApp({super.key, required this.state});

  final AppState state;

  @override
  State<HisabhApp> createState() => _HisabhAppState();
}

class _HisabhAppState extends State<HisabhApp> with WidgetsBindingObserver {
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

  /// Bank alerts arrive while the app is in the background, so the queue is
  /// drained again every time it comes forward rather than only at launch.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      widget.state.ingestBankAlerts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AppScope(
      state: state,
      child: AnimatedBuilder(
        animation: state,
        builder: (context, _) => MaterialApp(
          title: 'Hisabh',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: switch (state.settings.themeMode) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          },
          home: const HomeShell(),
        ),
      ),
    );
  }
}
