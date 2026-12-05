import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_colors.dart';
import '../view_models/favorite_detail_view_model.dart';

/// 영화 상세의 제목 옆에 놓는 북마크 버튼. RatingDialog는 그대로 둔다.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key});

  Future<void> _toggle(
    BuildContext context,
    FavoriteDetailViewModel vm,
  ) async {
    await vm.toggle();
    if (!context.mounted) return;
    final message = vm.errorMessage ??
        (vm.isFavorite ? '즐겨찾기에 추가했습니다.' : '즐겨찾기에서 삭제했습니다.');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<FavoriteDetailViewModel>(
      builder: (context, vm, _) {
        final busy = vm.isLoading || vm.isSaving;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: vm.isFavorite ? AppColors.primary : Colors.transparent,
                border: Border.all(color: AppColors.primary),
                borderRadius: BorderRadius.circular(12),
              ),
              child: busy
                  ? const Center(
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      ),
                    )
                  : IconButton(
                      padding: EdgeInsets.zero,
                      color: vm.isFavorite ? Colors.white : AppColors.primary,
                      onPressed: vm.hasLoadedStatus
                          ? () => _toggle(context, vm)
                          : null,
                      icon: Icon(
                        vm.isFavorite ? Icons.bookmark : Icons.bookmark_border,
                      ),
                    ),
            ),
            const SizedBox(height: 4),
            Text(
              '즐겨찾기',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: AppColors.primary),
            ),
            // 첫 여부 조회에 실패했을 때만 다시 확인할 수 있게 한다.
            if (!vm.hasLoadedStatus && !vm.isLoading)
              SizedBox(
                width: 48,
                child: IconButton(
                  tooltip: '여부 다시 확인',
                  padding: EdgeInsets.zero,
                  color: AppColors.errorRed,
                  onPressed: vm.load,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ),
          ],
        );
      },
    );
  }
}
