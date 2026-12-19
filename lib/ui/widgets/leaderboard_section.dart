import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../constants/app_strings.dart';
import '../../utils/leaderboard_calculator.dart';

class LeaderboardSection extends StatelessWidget {
  final List<Map<String, dynamic>> leaderboard;
  final LeaderboardSortMode sortMode;
  final ValueChanged<LeaderboardSortMode> onToggleSortMode;

  const LeaderboardSection({
    super.key,
    required this.leaderboard,
    this.sortMode = LeaderboardSortMode.rating,
    required this.onToggleSortMode,
  });

  String _dotsForRank(int index) {
    if (index == 0) return AppConstants.rankDotsFirst;
    if (index == 1) return AppConstants.rankDotsSecond;
    if (index == 2) return AppConstants.rankDotsThird;
    return AppConstants.rankDotsDefault;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.emoji_events, color: Colors.amber),
                  const SizedBox(width: 8),
                  Text(
                    AppStrings.leaderboardTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                  ),
                  const Spacer(),
                  if (sortMode == LeaderboardSortMode.rating)
                    Tooltip(
                      message: AppStrings.ratingFormulaTooltip,
                      triggerMode: TooltipTriggerMode.tap,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.chitBackground.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.chitBorder),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.balance,
                              size: 13,
                              color: AppColors.textSecondary,
                            ),
                            SizedBox(width: 4),
                            Text(
                              AppStrings.ratingModeLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            SizedBox(width: 3),
                            Icon(
                              Icons.info_outline,
                              size: 12,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _SortFilterChip(
                    label: AppStrings.sortByWins,
                    icon: Icons.emoji_events_outlined,
                    isSelected: sortMode == LeaderboardSortMode.wins,
                    onTap: () => onToggleSortMode(LeaderboardSortMode.wins),
                  ),
                  const SizedBox(width: 8),
                  _SortFilterChip(
                    label: AppStrings.sortByWinrate,
                    icon: Icons.percent,
                    isSelected: sortMode == LeaderboardSortMode.winrate,
                    onTap: () => onToggleSortMode(LeaderboardSortMode.winrate),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: leaderboard.isEmpty
              ? const Center(child: Text(AppStrings.noMembersFound))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 84),
                  itemCount: leaderboard.length,
                  itemBuilder: (context, index) {
                    final data = leaderboard[index];
                    final user = data['user'];
                    final int sessionsCount =
                        data['sessionsPlayed'] as int? ?? 0;
                    final int winsCount = data['wins'] as int? ?? 0;
                    final double winrateNum = sessionsCount > 0
                        ? (winsCount / sessionsCount * 100)
                        : 0.0;
                    final double ratingNum =
                        (data['rating'] as double?) ??
                            LeaderboardCalculator.computeObjectiveRating(
                              wins: winsCount,
                              games: sessionsCount,
                            );

                    final String primaryValue;
                    final String primaryLabel;
                    switch (sortMode) {
                      case LeaderboardSortMode.wins:
                        primaryValue = '$winsCount';
                        primaryLabel = AppStrings.winsStatLabel;
                        break;
                      case LeaderboardSortMode.winrate:
                        primaryValue = '${winrateNum.toStringAsFixed(1)}%';
                        primaryLabel = AppStrings.winrateLabel;
                        break;
                      case LeaderboardSortMode.rating:
                        primaryValue = ratingNum.toStringAsFixed(1);
                        primaryLabel = AppStrings.ratingLabel;
                        break;
                    }

                    final Color rankColor;
                    if (index == 0) {
                      rankColor = AppColors.rankGold;
                    } else if (index == 1) {
                      rankColor = AppColors.rankSilver;
                    } else if (index == 2) {
                      rankColor = AppColors.rankBronze;
                    } else {
                      rankColor = Colors.grey.shade300;
                    }

                    final Color textColor =
                        index < AppConstants.topMedalsCount
                            ? AppColors.textPrimary
                            : Colors.grey.shade700;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: index == 0
                          ? AppColors.leaderCardSurface
                          : AppColors.cardSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppConstants.cardBorderRadius,
                        ),
                        side: index == 0
                            ? BorderSide(
                                color: rankColor.withValues(alpha: 0.7),
                                width: 2,
                              )
                            : const BorderSide(
                                color: AppColors.cardBorder,
                                width: 1,
                              ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: rankColor.withValues(alpha: 0.25),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: rankColor,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${index + 1}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  height: 1.0,
                                  color: textColor,
                                ),
                              ),
                              Text(
                                _dotsForRank(index),
                                style: TextStyle(
                                  fontSize: 9,
                                  height: 1.0,
                                  letterSpacing: -0.5,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        title: Text(
                          user.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 2,
                            children: [
                              Text(
                                AppStrings.gamesCount(sessionsCount),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (sortMode != LeaderboardSortMode.wins)
                                Text(
                                  AppStrings.winsCount(winsCount),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              if (sortMode != LeaderboardSortMode.winrate)
                                Text(
                                  '${AppStrings.winrateLabel}: ${winrateNum.toStringAsFixed(1)}%',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              primaryValue,
                              style: const TextStyle(
                                fontSize: 18,
                                color: AppColors.primaryBrick,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              primaryLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SortFilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _SortFilterChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? AppColors.primaryBrick
          : AppColors.surfaceWhite.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color:
                  isSelected ? AppColors.primaryBrick : AppColors.chitBorder,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected ? Colors.white : AppColors.textPrimary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
