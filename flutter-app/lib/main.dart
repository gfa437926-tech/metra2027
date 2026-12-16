import 'package:flutter/material.dart';

import 'api_config.dart';
import 'core/auth/metra_auth.dart';

const _blue = Color(0xFF087CF0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MetraApp());
}

class MetraApp extends StatelessWidget {
  const MetraApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'METRA 2027',
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: _blue),
          scaffoldBackgroundColor: const Color(0xFFF3F6FC),
        ),
        home: ApiConfig.isConfigured
            ? const MetraAuthGate()
            : const MetraConfigurationScreen(),
      );
}
