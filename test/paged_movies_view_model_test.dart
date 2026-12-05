import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/data/services/tmdb_movie_service.dart';
import 'package:movielog/view_models/paged_movies_view_model.dart';

Map<String, dynamic> _pageJson({
  required int page,
  required List<int> movieIds,
  int totalPages = 1,
}) {
  return {
    'page': page,
    'results': [for (final id in movieIds) {'id': id}],
    'total_pages': totalPages,
    'total_results': movieIds.length,
  };
}

Response<dynamic> _pageResponse(
  RequestOptions options, {
  required int page,
  required List<int> movieIds,
  int totalPages = 1,
}) {
  return Response(
    requestOptions: options,
    statusCode: 200,
    data: _pageJson(page: page, movieIds: movieIds, totalPages: totalPages),
  );
}

void main() {
  test('다음 page 조회 실패 시 nextPage를 유지하고 같은 page를 재시도한다', () async {
    var nextPageShouldFail = true;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final page = options.queryParameters['page'] as int;
          if (page == 1) {
            handler.resolve(
              _pageResponse(options, page: 1, movieIds: [1, 2], totalPages: 3),
            );
            return;
          }
          if (nextPageShouldFail) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          handler.resolve(
            _pageResponse(options, page: 2, movieIds: [3], totalPages: 3),
          );
        },
      ),
    );
    final vm = PagedMoviesViewModel(tmdbApi: TmdbMovieService(dio));

    await vm.loadInitial();
    expect(vm.nextPage, 2);
    expect(vm.movies.map((m) => m.id), [1, 2]);

    await vm.loadNextPage();
    expect(vm.loadMoreError, isNotNull);
    expect(vm.nextPage, 2);
    expect(vm.movies.map((m) => m.id), [1, 2]);

    nextPageShouldFail = false;
    await vm.loadNextPage();
    expect(vm.loadMoreError, isNull);
    expect(vm.nextPage, 3);
    expect(vm.movies.map((m) => m.id), [1, 2, 3]);
  });

  test('조건이 바뀌면 이전 요청의 늦은 응답을 무시한다', () async {
    RequestOptions? pendingOptions;
    final staleCompleter = Completer<void>();
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final withGenres = options.queryParameters['with_genres'];
          if (withGenres == '1') {
            pendingOptions = options;
            await staleCompleter.future;
            handler.resolve(
              _pageResponse(pendingOptions!, page: 1, movieIds: [111]),
            );
            return;
          }
          handler.resolve(_pageResponse(options, page: 1, movieIds: [222]));
        },
      ),
    );
    final vm = PagedMoviesViewModel(tmdbApi: TmdbMovieService(dio));

    final first = vm.loadInitial(genreIds: [1]);
    await Future.delayed(Duration.zero);
    final second = vm.loadInitial(genreIds: [2]);
    await second;

    expect(vm.movies.map((m) => m.id), [222]);

    staleCompleter.complete();
    await first;

    // 늦게 끝난 첫 번째(장르 1) 요청이 두 번째(장르 2) 결과를 덮어쓰지 않아야 한다.
    expect(vm.movies.map((m) => m.id), [222]);
  });

  test('reloadFirstPage는 실패하면 기존 목록을 유지하고 false를 반환한다', () async {
    var shouldFail = false;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (shouldFail) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          final withGenres = options.queryParameters['with_genres'];
          final ids = withGenres == '9' ? [100] : [1, 2];
          handler.resolve(_pageResponse(options, page: 1, movieIds: ids));
        },
      ),
    );
    final vm = PagedMoviesViewModel(tmdbApi: TmdbMovieService(dio));

    await vm.loadInitial();
    expect(vm.movies.map((m) => m.id), [1, 2]);

    shouldFail = true;
    final ok1 = await vm.reloadFirstPage(genreIds: [9]);
    expect(ok1, isFalse);
    expect(vm.movies.map((m) => m.id), [1, 2]);

    shouldFail = false;
    final ok2 = await vm.reloadFirstPage(genreIds: [9]);
    expect(ok2, isTrue);
    expect(vm.movies.map((m) => m.id), [100]);
  });

  test('다음 page 응답에 이미 있는 movieId가 섞여 와도 중복을 제거한다', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final page = options.queryParameters['page'] as int;
          final ids = page == 1 ? [1, 2] : [2, 3];
          handler.resolve(
            _pageResponse(options, page: page, movieIds: ids, totalPages: 2),
          );
        },
      ),
    );
    final vm = PagedMoviesViewModel(tmdbApi: TmdbMovieService(dio));

    await vm.loadInitial();
    await vm.loadNextPage();

    expect(vm.movies.map((m) => m.id).toList(), [1, 2, 3]);
  });
}
