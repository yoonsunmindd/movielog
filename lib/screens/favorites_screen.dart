import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../data/models/favorite_list_item.dart';
import '../data/models/tmdb_movie_dto.dart';
import '../theme/app_colors.dart';
import '../view_models/favorites_view_model.dart';
import '../view_models/load_phase.dart';
import '../widgets/movielog_button.dart';
import '../widgets/tmdb_poster_image.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, required this.onOpenMovie});

  final Future<void> Function(TmdbMovieDto movie) onOpenMovie;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FavoritesViewModel>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: SvgPicture.asset(
            'assets/icons/arrow_back.svg',
            colorFilter: const ColorFilter.mode(
              AppColors.textPrimary,
              BlendMode.srcIn,
            ),
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('내 즐겨찾기', style: Theme.of(context).textTheme.titleLarge),
      ),
      body: Consumer<FavoritesViewModel>(
        builder: (context, vm, _) {
          switch (vm.phase) {
            case LoadPhase.idle:
            case LoadPhase.loading:
              return const _FavoritesLoading();
            case LoadPhase.empty:
              return const _FavoritesEmpty();
            case LoadPhase.error:
              return _FavoritesError(
                message: vm.errorMessage ?? '즐겨찾기를 불러오지 못했습니다.',
                onRetry: vm.refresh,
              );
            case LoadPhase.ready:
              return _FavoritesList(items: vm.items, onOpenMovie: _openMovie);
          }
        },
      ),
    );
  }

  Future<void> _openMovie(TmdbMovieDto movie) async {
    final favoritesViewModel = context.read<FavoritesViewModel>();
    await widget.onOpenMovie(movie);
    if (!mounted) return;
    // 돌아왔을 때 즐겨찾기 해제 등으로 바뀐 목록을 다시 반영한다.
    await favoritesViewModel.refresh();
  }
}

/// member가 아직 준비되지 않았을 때(혹은 조회에 실패했을 때) 보여주는 화면.
/// FavoritesViewModel은 member.email이 있어야 만들 수 있다.
class FavoritesMemberGate extends StatelessWidget {
  const FavoritesMemberGate({
    super.key,
    required this.isLoading,
    required this.onRetry,
  });

  final bool isLoading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: true,
        title: Text('내 즐겨찾기', style: Theme.of(context).textTheme.titleLarge),
      ),
      body: Center(
        child: isLoading
            ? const CircularProgressIndicator(color: AppColors.primary)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '내 정보를 불러오지 못했어요.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  MovieLogButton(label: '다시 시도', onPressed: onRetry, width: 160),
                ],
              ),
      ),
    );
  }
}

/// member는 준비됐지만 SessionGuard가 아직 새 계정으로 갱신되기 전 짧은 틈에 보여준다.
class FavoritesSessionGate extends StatelessWidget {
  const FavoritesSessionGate({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
    );
  }
}

class _FavoritesLoading extends StatelessWidget {
  const _FavoritesLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator(color: AppColors.primary));
  }
}

class _FavoritesEmpty extends StatelessWidget {
  const _FavoritesEmpty();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.bookmark_border,
              size: 48,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 16),
            Text('아직 즐겨찾기한 영화가 없습니다.', style: textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text(
              '영화 상세에서 북마크를 눌러보세요.',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoritesError extends StatelessWidget {
  const _FavoritesError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          MovieLogButton(label: '다시 시도', onPressed: onRetry, width: 160),
        ],
      ),
    );
  }
}

class _FavoritesList extends StatelessWidget {
  const _FavoritesList({required this.items, required this.onOpenMovie});

  final List<FavoriteListItem> items;
  final Future<void> Function(TmdbMovieDto movie) onOpenMovie;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => context.read<FavoritesViewModel>().refresh(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = items[index];
          return _FavoriteCard(item: item, onOpenMovie: onOpenMovie);
        },
      ),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({required this.item, required this.onOpenMovie});

  final FavoriteListItem item;
  final Future<void> Function(TmdbMovieDto movie) onOpenMovie;

  @override
  Widget build(BuildContext context) {
    final movie = item.movie;
    final textTheme = Theme.of(context).textTheme;

    final card = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: movie == null
                ? Container(
                    width: 64,
                    height: 96,
                    color: AppColors.primaryLight,
                    child: const Icon(
                      Icons.broken_image_outlined,
                      color: AppColors.primary,
                    ),
                  )
                : TmdbPosterImage(
                    posterPath: movie.posterPath,
                    width: 64,
                    height: 96,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movie?.title ?? 'TMDB #${item.favorite.movieId}',
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                if (movie == null)
                  Text(
                    item.errorMessage ?? '정보를 불러오지 못했습니다.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.errorRed,
                    ),
                  )
                else
                  Text(
                    '즐겨찾기한 영화',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
              ],
            ),
          ),
          if (movie == null)
            TextButton(
              onPressed: () => context.read<FavoritesViewModel>().refresh(),
              child: const Text('정보 다시 불러오기'),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Icon(Icons.chevron_right, color: AppColors.textTertiary),
            ),
        ],
      ),
    );

    if (movie == null) return card;
    return GestureDetector(
      onTap: () => onOpenMovie(movie),
      behavior: HitTestBehavior.opaque,
      child: card,
    );
  }
}
