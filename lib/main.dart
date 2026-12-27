import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'data/repositories/ritm_repository.dart';
import 'data/services/currency_api_service.dart';
import 'data/services/local_database_service.dart';
import 'data/services/notification_service.dart';
import 'ui/core/app_controller.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ru_RU');

  final repository = RitmRepository(
    databaseService: LocalDatabaseService(),
    currencyApiService: CurrencyApiService(),
    notificationService: NotificationService(),
  );
  final controller = AppController(repository: repository);
  await controller.initialize();

  runApp(RitmApp(controller: controller));
}

class RitmApp extends StatelessWidget {
  const RitmApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Ritm',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: controller.settings.themeMode,
          locale: const Locale('ru', 'RU'),
          supportedLocales: const [
            Locale('ru', 'RU'),
            Locale('en', 'US'),
          ],
          localizationsDelegates: const [
            ...GlobalMaterialLocalizations.delegates,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: AppShell(controller: controller),
        );
      },
    );
  }
}
