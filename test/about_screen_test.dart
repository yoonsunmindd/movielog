import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'package:movielog/data/services/app_info_service.dart';
import 'package:movielog/screens/about_screen.dart';
import 'package:movielog/view_models/about_view_model.dart';

void main() {
  testWidgets('앱 이름·버전·TMDB 출처 문구가 보인다', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'MovieLog',
      packageName: 'com.example.movielog',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<AboutViewModel>(
          create: (_) => AboutViewModel(AppInfoService())..load(),
          child: const AboutScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MovieLog'), findsOneWidget);
    expect(find.text('버전 1.0.0 (1)'), findsOneWidget);
    expect(
      find.text(
        'This product uses the TMDB API but is not endorsed or '
        'certified by TMDB.',
      ),
      findsOneWidget,
    );
  });
}
