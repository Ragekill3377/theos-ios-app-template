import 'package:go_router/go_router.dart';

import '../features/about/about_screen.dart';
import '../features/diagnostics/diagnostics_screen.dart';
import '../features/home/home_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/tools/device_info_screen.dart';
import '../features/tools/encoding_screen.dart';
import '../features/tools/files_screen.dart';
import '../features/tools/json_tool_screen.dart';
import '../features/tools/network_screen.dart';
import '../features/tools/text_tool_screen.dart';

abstract final class Routes {
  static const String home = '/';
  static const String json = '/tools/json';
  static const String text = '/tools/text';
  static const String encoding = '/tools/encoding';
  static const String device = '/tools/device';
  static const String files = '/tools/files';
  static const String network = '/tools/network';
  static const String settings = '/settings';
  static const String diagnostics = '/diagnostics';
  static const String about = '/about';
}

/// Creates a fresh router for one app instance so tests and hot restarts do
/// not share navigation state.
GoRouter createAppRouter() => GoRouter(
  initialLocation: Routes.home,
  routes: [
    GoRoute(path: Routes.home, builder: (context, state) => const HomeScreen()),
    GoRoute(path: Routes.json, builder: (context, state) => const JsonToolScreen()),
    GoRoute(path: Routes.text, builder: (context, state) => const TextToolScreen()),
    GoRoute(path: Routes.encoding, builder: (context, state) => const EncodingScreen()),
    GoRoute(path: Routes.device, builder: (context, state) => const DeviceInfoScreen()),
    GoRoute(path: Routes.files, builder: (context, state) => const FilesScreen()),
    GoRoute(path: Routes.network, builder: (context, state) => const NetworkScreen()),
    GoRoute(path: Routes.settings, builder: (context, state) => const SettingsScreen()),
    GoRoute(path: Routes.diagnostics, builder: (context, state) => const DiagnosticsScreen()),
    GoRoute(path: Routes.about, builder: (context, state) => const AboutScreen()),
  ],
);
