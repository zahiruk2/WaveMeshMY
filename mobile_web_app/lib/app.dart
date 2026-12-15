import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'features/consumer/consumer_home_screen.dart';
import 'state/jps_sync_state.dart';
import 'state/location_state.dart';
import 'widgets/glass.dart';

class WaveMeshApp extends StatelessWidget {
  const WaveMeshApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LocationState()..detect()),
        ChangeNotifierProvider(create: (_) => JpsSyncState()),
      ],
      child: MaterialApp(
        title: 'WaveMeshMY',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.light,
        builder: (context, child) => LiquidBackground(
          child: child ?? const SizedBox.shrink(),
        ),
        home: const ConsumerHomeScreen(),
      ),
    );
  }
}
