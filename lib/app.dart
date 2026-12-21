import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/visits/presentation/screens/today_visits_screen.dart';

class ShopVisitTrackerApp extends StatelessWidget {
  const ShopVisitTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shop Visit Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const TodayVisitsScreen(),
    );
  }
}
