import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'data/repositories/studio_repository.dart';
import 'data/services/byok_direct_tts_service.dart';
import 'data/services/local_prefs_service.dart';
import 'data/services/pro_backend_api_service.dart';
import 'data/services/secure_key_vault_service.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/app_shell.dart';

class _StudioScrollBehavior extends MaterialScrollBehavior {
  const _StudioScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = StudioRepository(
    keyVault: SecureKeyVaultService(),
    byokService: ByokDirectTtsService(),
    proService: ProBackendApiService(),
    prefsService: LocalPrefsService(),
  );
  runApp(AthanStudioApp(repository: repository));
}

class AthanStudioApp extends StatelessWidget {
  const AthanStudioApp({super.key, required this.repository});

  final StudioRepository repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Athan Studio — Myanmar AI Voice',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _StudioScrollBehavior(),
      theme: AppTheme.darkStudioTheme(),
      home: AppShell(repository: repository),
    );
  }
}
