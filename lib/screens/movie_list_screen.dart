import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../theme/app_colors.dart';
import '../view_models/load_phase.dart';
import '../view_models/movie_list_view_model.dart';
import '../view_models/paged_movies_view_model.dart';
import '../widgets/app_bar.dart';
import '../widgets/genre_filter_bottom_sheet.dart';
import '../widgets/movie_list_empty.dart';
import '../widgets/movie_list_error.dart';
import '../widgets/movie_list_loading.dart';
import '../widgets/movie_list_retry_dialog.dart';
import '../widgets/movie_page_footer.dart';
import '../widgets/movielog_bottom_nav_bar.dart';
import '../widgets/tmdb_movie_card.dart';

class MovieListScreen extends StatelessWidget {
  const MovieListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: MovieLogAppBar(
        title: '영화',
        actions: [
          IconButton(
            icon: SvgPicture.asset(
              'assets/icons/search.svg',
              width: 22,
              height: 22,
              colorFilter: const ColorFilter.mode(
                AppColors.textPrimary,
                BlendMode.srcIn,
              ),
            ),
            onPressed: () => context.push('/movies/search'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Consumer2<MovieListViewModel, PagedMoviesViewModel>(
              builder: (context, genreVm, pagedVm, _) {
                final enabled = !pagedVm.isReloading &&
                    pagedVm.phase != LoadPhase.loading;
                return Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: enabled
                          ? () => _openGenreFilter(context, genreVm, pagedVm)
                          : null,
                      icon: const Icon(Icons.tune, size: 18),
                      label: Text(_genreFilterLabel(genreVm)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Consumer<PagedMoviesViewModel>(
                builder: (context, pagedVm, _) {
                  switch (pagedVm.phase) {
                    case LoadPhase.idle:
                    case LoadPhase.loading:
                      return const MovieListLoading();
                    case LoadPhase.error:
                      return MovieListError(
                        onRetry: () => pagedVm.loadInitial(
                          genreIds: context.read<MovieListViewModel>()
                              .selectedGenreIds,
                        ),
                      );
                    case LoadPhase.empty:
                      return const MovieListEmpty(
                        message: '선택한 장르에 해당하는 영화가 없어요',
                      );
                    case LoadPhase.ready:
                      return RefreshIndicator(
                        onRefresh: () => _handleRefresh(context, pagedVm),
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverGrid(
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 16,
                                    crossAxisSpacing: 16,
                                    childAspectRatio: 0.52,
                                  ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) => TmdbMovieCard(
                                  movie: pagedVm.movies[index],
                                ),
                                childCount: pagedVm.movies.length,
                              ),
                            ),
                            // "더 보기" footer는 그리드 칸이 아니라 전체 너비로 붙인다.
                            SliverToBoxAdapter(
                              child: MoviePageFooter(vm: pagedVm),
                            ),
                          ],
                        ),
                      );
                  }
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const MovieLogBottomNavBar(currentIndex: 1),
    );
  }

  String _genreFilterLabel(MovieListViewModel genreVm) {
    final ids = genreVm.selectedGenreIds;
    if (ids == null || ids.isEmpty) return '전체';
    final names = genreVm.genres
        .where((genre) => ids.contains(genre.id))
        .map((genre) => genre.name);
    return names.isEmpty ? '전체' : names.join(', ');
  }

  Future<void> _openGenreFilter(
    BuildContext context,
    MovieListViewModel genreVm,
    PagedMoviesViewModel pagedVm,
  ) async {
    final result = await showGenreFilterBottomSheet(
      context,
      genres: genreVm.genres,
      initialSelected: {...?genreVm.selectedGenreIds},
    );
    if (result == null) return;

    final genreIds = genreVm.setPendingGenreChange(result.toList());

    if (pagedVm.movies.isEmpty) {
      await pagedVm.loadInitial(genreIds: genreIds);
      genreVm.markGenreChangeSucceeded();
      return;
    }

    final succeeded = await pagedVm.reloadFirstPage(genreIds: genreIds);
    if (succeeded) {
      genreVm.markGenreChangeSucceeded();
    } else if (context.mounted) {
      await _showRetryDialogLoop(context, genreVm, pagedVm);
    }
  }

  Future<void> _handleRefresh(
    BuildContext context,
    PagedMoviesViewModel pagedVm,
  ) async {
    final genreVm = context.read<MovieListViewModel>();
    final succeeded = await pagedVm.reloadFirstPage(
      genreIds: genreVm.selectedGenreIds,
    );
    if (succeeded) {
      genreVm.markGenreChangeSucceeded();
    } else if (context.mounted) {
      await _showRetryDialogLoop(context, genreVm, pagedVm);
    }
  }

  /// 실패할 때마다 Dialog를 다시 띄우고, 성공하거나 취소하면 멈춘다.
  Future<void> _showRetryDialogLoop(
    BuildContext context,
    MovieListViewModel genreVm,
    PagedMoviesViewModel pagedVm,
  ) async {
    while (true) {
      final shouldRetry = await showDialog<bool>(
        context: context,
        builder: (_) => const MovieListRetryDialog(),
      );

      if (shouldRetry != true) {
        genreVm.cancelPendingGenreChange();
        return;
      }

      final succeeded = await pagedVm.reloadFirstPage(
        genreIds: genreVm.selectedGenreIds,
      );
      if (succeeded) {
        genreVm.markGenreChangeSucceeded();
        return;
      }
      if (!context.mounted) return;
    }
  }
}
