import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/core/session/session_guard.dart';
import 'package:movielog/core/storage/token_storage.dart';
import 'package:movielog/data/services/auth_api_service.dart';
import 'package:movielog/data/services/favorite_api_service.dart';
import 'package:movielog/data/services/member_api_service.dart';
import 'package:movielog/data/services/tmdb_movie_service.dart';
import 'package:movielog/view_models/auth_view_model.dart';
import 'package:movielog/view_models/favorites_view_model.dart';
import 'package:movielog/view_models/load_phase.dart';
import 'package:movielog/view_models/session_ratings_store.dart';

class _FakeTokenStorage implements TokenStorage {
  String? token = 'token-abc';

  @override
  Future<void> saveAccessToken(String token) async => this.token = token;

  @override
  Future<String?> readAccessToken() async => token;

  @override
  Future<void> deleteAccessToken() async => token = null;
}

AuthViewModel _signedInAuthViewModel() {
  final authViewModel = AuthViewModel(
    AuthApiService(Dio()),
    MemberApiService(Dio()),
    _FakeTokenStorage(),
    SessionRatingsStore(),
  );
  authViewModel.status = AuthStatus.signedIn;
  return authViewModel;
}

SessionGuard _currentGuard(String accountId) {
  final guard = SessionGuard();
  guard.startSession(accountId);
  return guard;
}

Map<String, dynamic> _favoriteJson(int favoriteId, int movieId) {
  return {
    'favoriteId': favoriteId,
    'movieId': movieId,
    'createdAt': '2026-01-01T00:00:00.000Z',
  };
}

Response<dynamic> _favoritesListResponse(
  RequestOptions options,
  List<Map<String, dynamic>> favorites,
) {
  return Response(
    requestOptions: options,
    statusCode: 200,
    data: {
      'isSuccess': true,
      'code': 'COMMON200',
      'message': 'ok',
      'result': favorites,
    },
  );
}

void main() {
  const accountId = 'user@example.com';

  test('영화 정보 조회가 일부 실패해도 나머지 목록은 그대로 보여준다', () async {
    final favoriteDio = Dio();
    favoriteDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            _favoritesListResponse(options, [
              _favoriteJson(1, 10),
              _favoriteJson(2, 20),
            ]),
          );
        },
      ),
    );

    final tmdbDio = Dio();
    tmdbDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path == '/movie/10') {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'id': 10, 'title': '영화 10'},
              ),
            );
            return;
          }
          // movieId 20 조회는 실패한다.
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          );
        },
      ),
    );

    final vm = FavoritesViewModel(
      favoriteApi: FavoriteApiService(favoriteDio),
      tmdbApi: TmdbMovieService(tmdbDio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: _signedInAuthViewModel(),
    );

    await vm.refresh();

    expect(vm.phase, LoadPhase.ready);
    expect(vm.items.length, 2);
    expect(vm.items[0].movie?.title, '영화 10');
    expect(vm.items[1].movie, isNull);
    expect(vm.items[1].errorMessage, '영화 정보를 불러오지 못했습니다.');
  });

  test('늦게 도착한 이전 refresh 응답은 무시한다', () async {
    RequestOptions? pendingOptions;
    final staleCompleter = Completer<void>();
    final favoriteDio = Dio();
    favoriteDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.queryParameters.isEmpty && pendingOptions == null) {
            // 첫 번째 refresh: 응답을 지연시킨다.
            pendingOptions = options;
            await staleCompleter.future;
            handler.resolve(
              _favoritesListResponse(options, [_favoriteJson(1, 10)]),
            );
            return;
          }
          // 두 번째 refresh: 즉시 응답한다.
          handler.resolve(
            _favoritesListResponse(options, [_favoriteJson(2, 20)]),
          );
        },
      ),
    );

    final tmdbDio = Dio();
    tmdbDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final id = int.parse(options.path.split('/').last);
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'id': id, 'title': '영화 $id'},
            ),
          );
        },
      ),
    );

    final vm = FavoritesViewModel(
      favoriteApi: FavoriteApiService(favoriteDio),
      tmdbApi: TmdbMovieService(tmdbDio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: _signedInAuthViewModel(),
    );

    final first = vm.refresh();
    await Future.delayed(Duration.zero);
    final second = vm.refresh();
    await second;

    expect(vm.items.single.favorite.movieId, 20);

    staleCompleter.complete();
    await first;

    // 늦게 끝난 첫 번째 refresh가 두 번째 결과를 덮어쓰지 않아야 한다.
    expect(vm.items.single.favorite.movieId, 20);
  });
}
