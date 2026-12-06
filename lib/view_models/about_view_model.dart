import 'package:flutter/foundation.dart';

import '../data/services/app_info_service.dart';

class AboutViewModel extends ChangeNotifier {
  AboutViewModel(this._service);

  final AppInfoService _service;

  String _versionLabel = '불러오는 중...';
  bool _disposed = false;

  String get versionLabel => _versionLabel;

  Future<void> load() async {
    try {
      _versionLabel = await _service.getVersionLabel();
    } catch (_) {
      _versionLabel = '버전 정보를 불러올 수 없음';
    }
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
