/// Compile-time application metadata. Values are injected by the build script
/// from config/app.mk through Dart defines, with safe defaults for `flutter test`.
abstract final class AppInfo {
  static const String appName =
      String.fromEnvironment('AT_APP_NAME', defaultValue: 'AppTemplate');
  static const String displayName =
      String.fromEnvironment('AT_DISPLAY_NAME', defaultValue: 'App Template');
  static const String bundleId =
      String.fromEnvironment('AT_BUNDLE_ID', defaultValue: 'com.example.apptemplate');
  static const String version =
      String.fromEnvironment('AT_VERSION', defaultValue: '1.0.0');
  static const String buildNumber =
      String.fromEnvironment('AT_BUILD_NUMBER', defaultValue: '1');
  static const String deploymentTarget =
      String.fromEnvironment('AT_DEPLOYMENT_TARGET', defaultValue: '15.0');
  static const String flutterVersion =
      String.fromEnvironment('AT_FLUTTER_VERSION', defaultValue: '3.50.3');
  static const String buildMode =
      String.fromEnvironment('AT_BUILD_MODE', defaultValue: 'release');

  static String get fullVersion => '$version ($buildNumber)';
}
