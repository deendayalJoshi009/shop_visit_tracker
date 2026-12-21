import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';

class ShopVisitTrackerApp extends StatelessWidget {
  const ShopVisitTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shop Visit Tracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        appBar: AppBar(title: Text('Shop Visit Tracker')),
        body: const Center(child: Text('Project foundation ready')),
      ),
    );
  }
}
