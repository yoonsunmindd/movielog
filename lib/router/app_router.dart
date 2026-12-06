import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../core/session/session_guard.dart';
import '../data/models/tmdb_movie_dto.dart';
import '../data/services/app_info_service.dart';
import '../data/services/favorite_api_service.dart';
import '../data/services/member_api_service.dart';
import '../data/services/rating_api_service.dart';
import '../data/services/sign_up_service.dart';
import '../data/services/tmdb_movie_service.dart';
import '../screens/about_screen.dart';
import '../screens/edit_profile_screen.dart';
import '../screens/favorites_screen.dart';
import '../screens/splash_screen.dart';
import '../screens/login_screen.dart';
import '../screens/sign_up_screen.dart';
import '../screens/home_screen.dart';
import '../screens/movie_list_screen.dart';
import '../screens/movie_detail_loader.dart';
import '../screens/movie_search_screen.dart';
import '../screens/my_ratings_screen.dart';
import '../screens/profile_screen.dart';
import '../view_models/about_view_model.dart';
import '../view_models/auth_view_model.dart';
import '../view_models/edit_profile_view_model.dart';
import '../view_models/favorite_detail_view_model.dart';
import '../view_models/favorites_view_model.dart';
import '../view_models/movie_home_view_model.dart';
import '../view_models/movie_list_view_model.dart';
import '../view_models/my_ratings_view_model.dart';
import '../view_models/paged_movies_view_model.dart';
import '../view_models/session_ratings_store.dart';
import '../view_models/sign_up_view_model.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

const _publicPaths = {'/login', '/signup'};

/// 상태만 보고 순수하게 리다이렉트를 결정한다(비동기 호출 없음). 테스트하기
/// 쉽게 GoRouter와 분리해서 둔다.
String? authRedirect(AuthStatus status, String location) {
  final isPublic = _publicPaths.contains(location);

  switch (status) {
    case AuthStatus.initializing:
    case AuthStatus.retryRequired:
      return location == '/start' ? null : '/start';
    case AuthStatus.signedOut:
    case AuthStatus.authenticating:
      return isPublic ? null : '/login';
    case AuthStatus.signedIn:
      return (location == '/start' || isPublic) ? '/home' : null;
  }
}

class AppRouter {
  AppRouter._();

  static GoRouter createRouter(AuthViewModel authViewModel) {
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: '/start',
      refreshListenable: authViewModel,
      redirect: (context, state) =>
          authRedirect(authViewModel.status, state.matchedLocation),
      routes: [
        GoRoute(path: '/start', builder: (context, state) => const SplashScreen()),
        GoRoute(
          path: '/login',
          builder: (context, state) =>
              LoginScreen(justSignedUp: state.extra == true),
        ),
        GoRoute(
          path: '/signup',
          builder: (context, state) => ChangeNotifierProvider<SignUpViewModel>(
            create: (context) => SignUpViewModel(context.read<SignUpService>()),
            child: const SignUpScreen(),
          ),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) =>
              ChangeNotifierProvider<MovieHomeViewModel>(
                create: (context) =>
                    MovieHomeViewModel(context.read<TmdbMovieService>())
                      ..loadPopular(),
                child: const HomeScreen(),
              ),
        ),
        GoRoute(
          path: '/movies',
          builder: (context, state) => MultiProvider(
            providers: [
              ChangeNotifierProvider<MovieListViewModel>(
                create: (context) =>
                    MovieListViewModel(context.read<TmdbMovieService>())
                      ..loadGenres(),
              ),
              ChangeNotifierProvider<PagedMoviesViewModel>(
                create: (context) =>
                    PagedMoviesViewModel(tmdbApi: context.read<TmdbMovieService>())
                      ..loadInitial(),
              ),
            ],
            child: const MovieListScreen(),
          ),
          routes: [
            // 정적인 search를 동적인 :movieId보다 먼저 등록한다. 순서가 바뀌면
            // "search"가 영화 id로 해석된다.
            GoRoute(
              path: 'search',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) => ChangeNotifierProvider(
                create: (context) => PagedMoviesViewModel(
                  tmdbApi: context.read<TmdbMovieService>(),
                ),
                child: MovieSearchScreen(
                  onOpenMovie: (movie) async {
                    await context.push('/movies/${movie.id}', extra: movie);
                  },
                ),
              ),
            ),
            GoRoute(
              path: ':movieId',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) {
                final movieId = int.tryParse(
                  state.pathParameters['movieId'] ?? '',
                );
                if (movieId == null) return const MovieDetailInvalidIdScreen();

                final member = context.watch<AuthViewModel>().member;
                final guard = context.read<SessionGuard>();
                // 내 정보가 준비되고 현재 세션과 일치할 때까지 로딩을 보여준다.
                if (member == null || guard.accountId != member.email) {
                  return const MovieDetailSessionGate();
                }

                return ChangeNotifierProvider<FavoriteDetailViewModel>(
                  // 계정이나 세션이 바뀌면 이전 사용자의 즐겨찾기 상태를 버리고 새로 만든다.
                  key: ValueKey('${member.email}:${guard.generation}'),
                  create: (context) => FavoriteDetailViewModel(
                    movieId: movieId,
                    favoriteApi: context.read<FavoriteApiService>(),
                    sessionGuard: guard,
                    accountId: member.email,
                    authViewModel: context.read<AuthViewModel>(),
                  ),
                  child: MovieDetailLoader(
                    movieId: movieId,
                    initialMovie: state.extra as TmdbMovieDto?,
                  ),
                );
              },
            ),
          ],
        ),
        GoRoute(
          path: '/my',
          builder: (context, state) => const ProfileScreen(),
          routes: [
            GoRoute(
              path: 'ratings',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) =>
                  ChangeNotifierProvider<MyRatingsViewModel>(
                    create: (context) => MyRatingsViewModel(
                      context.read<RatingApiService>(),
                      context.read<TmdbMovieService>(),
                      context.read<AuthViewModel>(),
                      context.read<SessionRatingsStore>(),
                    )..load(),
                    child: const MyRatingsScreen(),
                  ),
            ),
            GoRoute(
              path: 'favorites',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) {
                final auth = context.watch<AuthViewModel>();
                final member = auth.member;
                if (member == null) {
                  return FavoritesMemberGate(
                    isLoading: auth.memberStatus == MemberLoadStatus.loading,
                    onRetry: () => auth.loadMember(force: true),
                  );
                }
                final guard = context.read<SessionGuard>();
                if (guard.accountId != member.email) {
                  return const FavoritesSessionGate();
                }
                return ChangeNotifierProvider<FavoritesViewModel>(
                  key: ValueKey('${member.email}:${guard.generation}'),
                  create: (context) => FavoritesViewModel(
                    favoriteApi: context.read<FavoriteApiService>(),
                    tmdbApi: context.read<TmdbMovieService>(),
                    sessionGuard: guard,
                    accountId: member.email,
                    authViewModel: context.read<AuthViewModel>(),
                  ),
                  child: FavoritesScreen(
                    onOpenMovie: (movie) async {
                      await context.push('/movies/${movie.id}', extra: movie);
                    },
                  ),
                );
              },
            ),
            GoRoute(
              path: 'about',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) => ChangeNotifierProvider(
                create: (_) => AboutViewModel(AppInfoService())..load(),
                child: const AboutScreen(),
              ),
            ),
            GoRoute(
              path: 'profile/edit',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) => Consumer<AuthViewModel>(
                builder: (context, auth, _) {
                  final member = auth.member;
                  if (member == null) {
                    return EditProfileMemberGate(
                      isLoading: auth.memberStatus == MemberLoadStatus.loading,
                      onRetry: () => auth.loadMember(force: true),
                    );
                  }
                  return ChangeNotifierProvider<EditProfileViewModel>(
                    create: (context) => EditProfileViewModel(
                      context.read<MemberApiService>(),
                      auth,
                      member,
                    ),
                    child: const EditProfileScreen(),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
