import 'package:shared_preferences/shared_preferences.dart';

class OnboardingStore {
  static const _key = 'tripply.onboarding.completed';
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<bool> isCompleted() async => await _preferences.getBool(_key) ?? false;

  Future<void> complete() => _preferences.setBool(_key, true);
}
