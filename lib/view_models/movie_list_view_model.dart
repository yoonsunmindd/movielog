import 'package:flutter/foundation.dart';
import '../data/models/tmdb_genre_dto.dart';
import '../data/services/tmdb_movie_service.dart';

/// 영화 목록 화면의 장르 필터 선택 상태만 관리한다. 영화 목록 자체(페이지네이션)는
/// PagedMoviesViewModel이 맡는다.
class MovieListViewModel extends ChangeNotifier {
  final TmdbMovieService _service;

  MovieListViewModel(this._service);

  List<TmdbGenreDto> genres = [];
  List<int>? selectedGenreIds;
  List<int>? _lastSuccessfulGenreIds;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> loadGenres() async {
    try {
      genres = await _service.fetchGenres();
    } catch (e) {
      // 장르 목록만 실패해도 "전체"로 영화 목록 로딩은 그대로 진행한다.
      genres = [];
    }
    if (!_disposed) notifyListeners();
  }

  /// BottomSheet에서 "확인"을 누른 직후 호출한다. 선택이 없으면(빈 리스트)
  /// null로 정규화해서 with_genres 없이 "전체"로 취급한다. 아직 서버 조회
  /// 성공을 기다리는 중이라도 화면의 선택 라벨은 바로 갱신한다.
  List<int>? setPendingGenreChange(List<int>? genreIds) {
    selectedGenreIds = (genreIds == null || genreIds.isEmpty)
        ? null
        : genreIds;
    notifyListeners();
    return selectedGenreIds;
  }

  /// 선택한 장르로 목록 조회가 성공했을 때 호출한다.
  void markGenreChangeSucceeded() {
    _lastSuccessfulGenreIds = selectedGenreIds;
  }

  /// 재시도 Dialog에서 "취소"를 눌렀을 때 호출한다. 선택 라벨을 마지막으로
  /// 성공했던 장르로 되돌려서, 화면에 보이는 목록과 라벨이 다시 일치하게 한다.
  void cancelPendingGenreChange() {
    selectedGenreIds = _lastSuccessfulGenreIds;
    notifyListeners();
  }
}
