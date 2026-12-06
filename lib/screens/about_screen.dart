import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_colors.dart';
import '../view_models/about_view_model.dart';
import '../widgets/app_bar.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const routePath = '/my/about';

  @override
  Widget build(BuildContext context) {
    final versionLabel = context.watch<AboutViewModel>().versionLabel;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: const MovieLogAppBar(title: '앱 정보'),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 24),
          Center(
            child: Image.asset('assets/logos/movielog_logo.png', width: 80),
          ),
          const SizedBox(height: 24),
          Text(
            'MovieLog',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          // 프로필 화면에서 이메일에 쓰는 스타일을 그대로 재사용한다.
          Text(
            '버전 $versionLabel',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '영화 정보 · TMDB',
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Image.asset(
                  'assets/logos/tmdb_logo.png',
                  width: 72,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 16),
                Text(
                  'This product uses the TMDB API but is not endorsed or '
                  'certified by TMDB.',
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Text('오픈소스 라이선스', style: textTheme.titleMedium),
          const SizedBox(height: 16),
          Text('Manrope · Material Symbols', style: textTheme.bodyMedium),
          TextButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'MovieLog',
            ),
            child: const Text('Flutter/패키지 라이선스 보기'),
          ),
        ],
      ),
    );
  }
}
