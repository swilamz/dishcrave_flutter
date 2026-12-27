import 'package:shared_preferences/shared_preferences.dart';

/// Keep the opt-in website widget capture isolated from device preferences.
void resetWebsitePreferences() => SharedPreferences.setMockInitialValues({});
