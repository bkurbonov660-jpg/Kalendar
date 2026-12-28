import 'dart:ui' show PlatformDispatcher;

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
  FlutterError.onError = (details) {
    debugPrint('FlutterError: ${details.exception.runtimeType}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('PlatformDispatcher error: ${error.runtimeType}');
    return true;
  };
  try {
    await initializeDateFormatting('ru_RU');
  } catch (_) {
    // Non-fatal fallback.
  }

  final repository = RitmRepository(
    databaseService: LocalDatabaseService(),
    currencyApiService: CurrencyApiService(),
    notificationService: NotificationService(),
  );
  final controller = AppController(repository: repository);
  runApp(RitmApp(controller: controller));
}

class RitmApp extends StatefulWidget {
  const RitmApp({super.key, required this.controller});
  final AppController controller;

  @override
  State<RitmApp> createState() => _RitmAppState();
}

class _RitmAppState extends State<RitmApp> {
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.controller.settings.themeMode;
    widget.controller.addListener(_onControllerChanged);
    if (!widget.controller.hasInitialized) {
      widget.controller.initialize();
    }
  }

  @override
  void didUpdateWidget(covariant RitmApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _themeMode = widget.controller.settings.themeMode;
      widget.controller.addListener(_onControllerChanged);
      if (!widget.controller.hasInitialized) {
        widget.controller.initialize();
      }
    }
  }

  void _onControllerChanged() {
    final next = widget.controller.settings.themeMode;
    if (next != _themeMode && mounted) {
      setState(() => _themeMode = next);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ritm',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      locale: const Locale('ru', 'RU'),
      supportedLocales: const [
        Locale('ru', 'RU'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: AppShell(controller: widget.controller),
    );
  }
}
