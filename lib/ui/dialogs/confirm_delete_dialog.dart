import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../providers/group_provider.dart';
import '../../utils/snackbar_helper.dart';

Future<bool> showDeleteConfirmationDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(AppStrings.cancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.errorRed,
            foregroundColor: Colors.white,
          ),
          child: const Text(AppStrings.delete),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<bool> confirmAndDeleteSession(
  BuildContext context, {
  required GroupProvider groupProvider,
  required String sessionId,
  bool popOnSuccess = false,
}) async {
  final confirmed = await showDeleteConfirmationDialog(
    context,
    title: AppStrings.deleteSessionTitle,
    message: AppStrings.deleteSessionMessage,
  );
  if (!confirmed || !context.mounted) return false;

  final success = await groupProvider.deleteSession(sessionId);
  if (!context.mounted) return false;
  if (success) {
    if (popOnSuccess) Navigator.pop(context);
    SnackbarHelper.showSuccess(context, AppStrings.sessionDeletedSuccess);
  } else {
    SnackbarHelper.showError(context, AppStrings.deleteSessionFailedError);
  }
  return success;
}

Future<bool> confirmAndDeleteRound(
  BuildContext context, {
  required GroupProvider groupProvider,
  required String sessionId,
  required String roundId,
  bool popOnSuccess = false,
}) async {
  final confirmed = await showDeleteConfirmationDialog(
    context,
    title: AppStrings.deleteRoundTitle,
    message: AppStrings.deleteRoundMessage,
  );
  if (!confirmed || !context.mounted) return false;

  final success = await groupProvider.deleteRound(sessionId, roundId);
  if (!context.mounted) return false;
  if (success) {
    if (popOnSuccess) Navigator.pop(context);
    SnackbarHelper.showSuccess(context, AppStrings.roundDeletedSuccess);
  } else {
    SnackbarHelper.showError(context, AppStrings.deleteRoundFailedError);
  }
  return success;
}
