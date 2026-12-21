import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shop_visit_tracker/app.dart';

void main() {
  testWidgets('application bootstrap renders the temporary home', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: ShopVisitTrackerApp()));

    expect(find.text('Shop Visit Tracker'), findsOneWidget);
    expect(find.text('Project foundation ready'), findsOneWidget);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Shop Visit Tracker');
    expect(app.debugShowCheckedModeBanner, isFalse);
    expect(tester.takeException(), isNull);
  });
}
