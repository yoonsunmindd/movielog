import 'package:flutter/foundation.dart';
import '../core/utils/safe_notify.dart';
import '../data/models/tmdb_movie_dto.dart';
import '../data/models/tmdb_movie_page.dart';
import '../data/services/tmdb_movie_service.dart';
import 'load_phase.dart';

/// 영화 목록 화면의 "더 보기" 페이지네이션 상태. 장르 조건은 화면이
/// 넘겨주고, 이 ViewModel은 TMDB page 조회·중복 제거·이어붙이기만 맡는다.
class PagedMoviesViewModel extends ChangeNotifier with SafeNotify {
  PagedMoviesViewModel({required this.tmdbApi});

  final TmdbMovieService tmdbApi;

  LoadPhase phase = LoadPhase.idle;
  final List<TmdbMovieDto> movies = [];
  int nextPage = 1;
  int totalPages = 1;
  static const maxTmdbPage = 500;

  // 다음 page를 요청 중인지("더 보기").
  bool isLoadingMore = false;
  // 장르 변경·pull-to-refresh로 기존 목록을 보여준 채 첫 page를 다시
  // 불러오는 중인지. 실패해도 기존 movies는 그대로 둔다.
  bool isReloading = false;

  bool get hasMore => nextPage <= totalPages;
  String? errorMessage;
  String? loadMoreError;
  int _requestGeneration = 0;
  List<int>? _genreIds;
  String _query = '';

  // 영화 목록은 genreIds만, 검색 화면은 query만 넘긴다(동시에 쓰지 않는다).
  Future<void> loadInitial({List<int>? genreIds, String query = ''}) async {
    if (isDisposed) return;
    _genreIds = genreIds;
    _query = query.trim();
    final generation = ++_requestGeneration;
    phase = LoadPhase.loading;
    errorMessage = null;
    loadMoreError = null;
    isLoadingMore = false;
    isReloading = false;
    movies.clear();
    nextPage = 1;
    totalPages = 1;
    notifyIfAlive();
    try {
      final page = await _fetchPage(1, genreIds, _query);
      if (generation != _requestGeneration || isDisposed) return;
      _applyFirstPage(page);
    } catch (_) {
      if (generation != _requestGeneration || isDisposed) return;
      phase = LoadPhase.error;
      errorMessage = _query.isEmpty
          ? '영화 목록을 불러오지 못했습니다.'
          : '검색 결과를 불러오지 못했습니다.';
    } finally {
      if (generation == _requestGeneration && !isDisposed) notifyIfAlive();
    }
  }

  /// 장르 변경·pull-to-refresh 전용: 실패해도 기존 movies·조건을 그대로 둬서
  /// 호출한 화면(재시도 Dialog)이 다시 시도하게 한다. 성공하면 true, 실패하면
  /// false를 돌려준다.
  Future<bool> reloadFirstPage({List<int>? genreIds}) async {
    if (isDisposed || isReloading || phase == LoadPhase.loading) return true;
    final generation = ++_requestGeneration;
    isReloading = true;
    notifyIfAlive();
    try {
      final page = await _fetchPage(1, genreIds, '');
      if (generation != _requestGeneration || isDisposed) return true;
      _genreIds = genreIds;
      _query = '';
      _applyFirstPage(page);
      return true;
    } catch (_) {
      if (generation != _requestGeneration || isDisposed) return true;
      return false;
    } finally {
      if (generation == _requestGeneration && !isDisposed) {
        isReloading = false;
        notifyIfAlive();
      }
    }
  }

  // 실패해도 nextPage를 올리지 않아 같은 page를 다시 요청할 수 있다.
  Future<void> loadNextPage() async {
    if (isDisposed || isLoadingMore || !hasMore || phase != LoadPhase.ready) {
      return;
    }
    final generation = _requestGeneration;
    final pageToLoad = nextPage;
    isLoadingMore = true;
    loadMoreError = null;
    notifyIfAlive();
    try {
      final page = await _fetchPage(pageToLoad, _genreIds, _query);
      if (generation != _requestGeneration || isDisposed) return;
      _appendPage(page);
    } catch (_) {
      if (generation != _requestGeneration || isDisposed) return;
      loadMoreError = '추가 영화 조회에 실패했습니다.';
    } finally {
      if (generation == _requestGeneration && !isDisposed) {
        isLoadingMore = false;
        notifyIfAlive();
      }
    }
  }

  Future<TmdbMoviePageDto> _fetchPage(
    int page,
    List<int>? genreIds,
    String query,
  ) async {
    final result = query.isNotEmpty
        ? await tmdbApi.searchMovies(page: page, query: query)
        : await tmdbApi.discoverMovies(page: page, genreIds: genreIds);
    if (result.page != page || result.page < 1 || result.totalPages < 0) {
      throw const FormatException('TMDB page metadata is inconsistent.');
    }
    return result;
  }

  void _applyFirstPage(TmdbMoviePageDto page) {
    movies
      ..clear()
      ..addAll(_dedupe(page.results));
    totalPages = page.totalPages > maxTmdbPage ? maxTmdbPage : page.totalPages;
    nextPage = page.page + 1;
    phase = movies.isEmpty ? LoadPhase.empty : LoadPhase.ready;
  }

  void _appendPage(TmdbMoviePageDto page) {
    movies.addAll(_dedupe(page.results));
    totalPages = page.totalPages > maxTmdbPage ? maxTmdbPage : page.totalPages;
    nextPage = page.page + 1;
  }

  List<TmdbMovieDto> _dedupe(List<TmdbMovieDto> incoming) {
    final seen = movies.map((movie) => movie.id).toSet();
    return incoming
        .where((movie) => seen.add(movie.id))
        .toList(growable: false);
  }
}
