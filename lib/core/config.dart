/// Build-time configuration.
///
///   flutter run --dart-define=API_URL=http://10.0.2.2:8000/api/v1   (Android emulator → PC)
///   flutter run --dart-define=API_URL=https://eparnio-api-vd5z.onrender.com/api/v1   (hosted API, Render)
///
/// Without API_URL the app runs in demo mode on local sample data.
abstract final class AppConfig {
  static const apiUrl = String.fromEnvironment('API_URL');
  static bool get apiEnabled => apiUrl.isNotEmpty;
}
