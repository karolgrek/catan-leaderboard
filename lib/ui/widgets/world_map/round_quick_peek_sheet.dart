import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_constants.dart';
import '../../../constants/app_strings.dart';
import '../../../models/session_model.dart';
import '../../../models/user_model.dart';
import '../../../utils/date_formatters.dart';
import '../../screens/round_editor_screen.dart';
import '../round_photo_picker.dart';
import 'world_map_nodes.dart';

void showRoundQuickPeekSheet({
  required BuildContext context,
  required SessionModel session,
  required RoundModel round,
  required int roundIndex,
  required List<UserModel> members,
  required String Function(String uid) memberName,
}) {
  final String? winnerName =
      round.winnerUid != null ? memberName(round.winnerUid!) : null;
  final List<String> displayExpansions = round.expansions
      .where((e) => e != 'Základ' && e != 'Base Game')
      .map(normalizeExpansionName)
      .toList();
  if (round.players.length > AppConstants.maxStandardPlayers &&
      !displayExpansions.contains(kFiveSixPlayerExtension)) {
    displayExpansions.insert(0, kFiveSixPlayerExtension);
  }
  final bool hasPhotos = round.winnerPhotoUrl != null ||
      round.boardPhotoUrl != null ||
      round.partyPhotoUrl != null;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceWhite,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.drawerBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.chitBackground,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.chitBorder),
                    ),
                    child: Text(
                      AppStrings.roundNumberTitle(roundIndex + 1),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    DateFormatter.toReadableDate(session.date),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  if (round.isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.activeGreen),
                      ),
                      child: const Text(
                        AppStrings.activeGameLabel,
                        style: TextStyle(
                          color: AppColors.activeGreen,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (winnerName != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.leaderCardSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.rankGold, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.workspace_premium,
                        color: Colors.amber.shade700,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        AppStrings.winnerPrefix(winnerName),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: round.players.asMap().entries.map((entry) {
                  final color =
                      catanPawnColors[entry.key % catanPawnColors.length];
                  final isWinner = entry.value == round.winnerUid;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isWinner
                          ? AppColors.chitBackground
                          : AppColors.parchmentBase.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isWinner
                            ? AppColors.rankGold
                            : AppColors.cardBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.black54,
                              width: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          memberName(entry.value),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                isWinner ? FontWeight.bold : FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              if (displayExpansions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  AppStrings.expansionsPrefix(displayExpansions.join(', ')),
                  style: const TextStyle(
                    fontStyle: FontStyle.italic,
                    fontSize: 13,
                    color: AppColors.primaryBrick,
                  ),
                ),
              ],
              if (round.notes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  AppStrings.notesPrefix(round.notes),
                  style: const TextStyle(
                    fontStyle: FontStyle.italic,
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (hasPhotos) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (round.winnerPhotoUrl != null)
                      RoundPhotoThumbnail(
                        url: round.winnerPhotoUrl!,
                        label: AppStrings.winnerThumbLabel,
                        icon: Icons.person,
                      ),
                    if (round.boardPhotoUrl != null)
                      RoundPhotoThumbnail(
                        url: round.boardPhotoUrl!,
                        label: AppStrings.boardThumbLabel,
                        icon: Icons.grid_on,
                      ),
                    if (round.partyPhotoUrl != null)
                      RoundPhotoThumbnail(
                        url: round.partyPhotoUrl!,
                        label: AppStrings.partyThumbLabel,
                        icon: Icons.groups,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RoundEditorScreen(
                          sessionId: session.id,
                          round: round,
                          members: members,
                          isFinishing: false,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text(AppStrings.openRoundButton),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
