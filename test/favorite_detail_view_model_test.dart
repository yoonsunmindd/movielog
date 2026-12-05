import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movielog/core/session/session_guard.dart';
import 'package:movielog/core/storage/token_storage.dart';
import 'package:movielog/data/services/auth_api_service.dart';
import 'package:movielog/data/services/favorite_api_service.dart';
import 'package:movielog/data/services/member_api_service.dart';
import 'package:movielog/view_models/auth_view_model.dart';
import 'package:movielog/view_models/favorite_detail_view_model.dart';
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

Response<dynamic> _okResponse(RequestOptions options, Object? result) {
  return Response(
    requestOptions: options,
    statusCode: 200,
    data: {'isSuccess': true, 'code': 'COMMON200', 'message': 'ok', 'result': result},
  );
}

DioException _rejectWith(RequestOptions options, String code, int statusCode) {
  return DioException(
    requestOptions: options,
    response: Response(
      requestOptions: options,
      statusCode: statusCode,
      data: {'isSuccess': false, 'code': code, 'message': 'error'},
    ),
  );
}

void main() {
  const movieId = 42;
  const accountId = 'user@example.com';

  test('토글 실패가 409면 서버 상태(이미 등록됨)로 동기화한다', () async {
    var checkCalls = 0;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'GET') {
            checkCalls++;
            // 최초 조회(false) -> 토글 409 이후 재조회(true, 서버 실제 상태)
            final isFavorite = checkCalls > 1;
            handler.resolve(_okResponse(options, {'isFavorite': isFavorite}));
            return;
          }
          if (options.method == 'POST') {
            handler.reject(_rejectWith(options, 'FAVORITE409_1', 409));
            return;
          }
          handler.next(options);
        },
      ),
    );

    final vm = FavoriteDetailViewModel(
      movieId: movieId,
      favoriteApi: FavoriteApiService(dio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: _signedInAuthViewModel(),
    );

    await vm.load();
    expect(vm.isFavorite, isFalse);

    await vm.toggle(); // 아직 등록 안 된 줄 알고 addFavorite 시도 -> 409
    expect(vm.isFavorite, isTrue); // 서버 실제 상태로 동기화
    expect(vm.errorMessage, isNull);
  });

  test('토글 실패가 404면 서버 상태(이미 해제됨)로 동기화한다', () async {
    var checkCalls = 0;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'GET') {
            checkCalls++;
            final isFavorite = checkCalls == 1; // 최초 true, 재조회는 false
            handler.resolve(_okResponse(options, {'isFavorite': isFavorite}));
            return;
          }
          if (options.method == 'DELETE') {
            handler.reject(_rejectWith(options, 'FAVORITE404_1', 404));
            return;
          }
          handler.next(options);
        },
      ),
    );

    final vm = FavoriteDetailViewModel(
      movieId: movieId,
      favoriteApi: FavoriteApiService(dio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: _signedInAuthViewModel(),
    );

    await vm.load();
    expect(vm.isFavorite, isTrue);

    await vm.toggle(); // 해제 시도 -> 이미 해제돼 있었다는 404
    expect(vm.isFavorite, isFalse);
    expect(vm.errorMessage, isNull);
  });

  test('토글이 일반 오류로 실패하면 이전 상태를 유지한다', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'GET') {
            handler.resolve(_okResponse(options, {'isFavorite': true}));
            return;
          }
          if (options.method == 'DELETE') {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          handler.next(options);
        },
      ),
    );

    final vm = FavoriteDetailViewModel(
      movieId: movieId,
      favoriteApi: FavoriteApiService(dio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: _signedInAuthViewModel(),
    );

    await vm.load();
    expect(vm.isFavorite, isTrue);

    await vm.toggle();
    expect(vm.isFavorite, isTrue); // before 값 유지
    expect(vm.errorMessage, '즐겨찾기 해제에 실패했습니다.');
  });

  test('AUTH401_3이면 세션을 만료시킨다', () async {
    final authViewModel = _signedInAuthViewModel();
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(_rejectWith(options, 'AUTH401_3', 401));
        },
      ),
    );

    final vm = FavoriteDetailViewModel(
      movieId: movieId,
      favoriteApi: FavoriteApiService(dio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: authViewModel,
    );

    await vm.load();

    expect(authViewModel.status, AuthStatus.signedOut);
    expect(authViewModel.sessionExpired, isTrue);
  });

  test('dispose 뒤에 도착한 응답은 상태에 반영하지 않는다', () async {
    final completer = Completer<Response<dynamic>>();
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final response = await completer.future;
          handler.resolve(response);
        },
      ),
    );

    final vm = FavoriteDetailViewModel(
      movieId: movieId,
      favoriteApi: FavoriteApiService(dio),
      sessionGuard: _currentGuard(accountId),
      accountId: accountId,
      authViewModel: _signedInAuthViewModel(),
    );

    final future = vm.load();
    vm.dispose();
    completer.complete(_okResponse(RequestOptions(path: '/v8/favorites/$movieId'), {
      'isFavorite': true,
    }));

    await future; // 예외 없이 끝나야 한다.
    expect(vm.hasLoadedStatus, isFalse);
    expect(vm.isFavorite, isFalse);
  });
}
