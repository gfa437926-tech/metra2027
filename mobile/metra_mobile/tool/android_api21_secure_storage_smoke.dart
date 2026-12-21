import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _success = 'METRA_ANDROID_API21_SECURE_STORAGE_OK';
const _failure = 'METRA_ANDROID_API21_SECURE_STORAGE_FAILED';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  var result = _failure;
  try {
    await storage.write(key: 'metra_api21_ci_probe', value: 'secure-storage-round-trip');
    final value = await storage.read(key: 'metra_api21_ci_probe');
    if (value != 'secure-storage-round-trip') {
      throw StateError('Secure storage round-trip mismatch');
    }
    await storage.delete(key: 'metra_api21_ci_probe');
    result = _success;
  } catch (error) {
    // Do not print data or platform exception details into CI logs.
    print('$_failure:${error.runtimeType}');
  }

  if (result == _success) {
    print(_success);
  }
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: Center(child: Text(result)),
    ),
  ));
}
