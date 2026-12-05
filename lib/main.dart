import 'package:flutter/material.dart';
import 'data/repositories/monitor_repository.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/auth/login_screen.dart';
import 'ui/features/shell/monitor_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = MonitorRepository()..initialize();
  runApp(TotalSolutionMonitorApp(repository: repository));
}

class TotalSolutionMonitorApp extends StatelessWidget {
  const TotalSolutionMonitorApp({
    super.key,
    required this.repository,
    this.allowFontFetching = true,
  });

  final MonitorRepository repository;
  final bool allowFontFetching;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Total Solution Monitor',
      theme: AppTheme.buildTheme(allowFontFetching: allowFontFetching),
      home: ListenableBuilder(
        listenable: repository,
        builder: (context, _) {
          if (!repository.isAuthenticated) {
            return LoginScreen(repository: repository);
          }
          return MonitorShell(repository: repository);
        },
      ),
    );
  }
}
