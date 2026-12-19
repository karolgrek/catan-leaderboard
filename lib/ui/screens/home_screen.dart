import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../constants/app_strings.dart';
import '../../providers/group_provider.dart';
import '../../utils/snackbar_helper.dart';
import '../dialogs/notifications_dialog.dart';
import '../widgets/leaderboard_section.dart';
import '../widgets/sessions_section.dart';
import 'session_editor_screen.dart';
import 'group_selection_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SessionsSheetState _sessionsState = SessionsSheetState.half;

  @override
  Widget build(BuildContext context) {
    final groupProvider = Provider.of<GroupProvider>(context);
    final group = groupProvider.activeGroup;

    if (groupProvider.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (group == null) {
      return const GroupSelectionScreen();
    }

    final leaderboard = groupProvider.getLeaderboard();
    final sessions = groupProvider.sessions;
    final members = groupProvider.groupMembers;
    final bool isExpanded = _sessionsState == SessionsSheetState.expanded;
    final bool isCollapsed = _sessionsState == SessionsSheetState.collapsed;
    final double bottomSafe = MediaQuery.paddingOf(context).bottom;
    final double collapsedHeight = SessionsSection.collapsedHeight + bottomSafe;

    return Scaffold(
      appBar: AppBar(
        title: Text(group.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Provider.of<GroupProvider>(
              context,
              listen: false,
            ).clearActiveGroup();
          },
        ),
        actions: [
          const NotificationBellButton(),
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: AppStrings.copyGroupCodeTooltip(group.inviteCode),
            onPressed: () {
              final code = group.inviteCode;
              Clipboard.setData(ClipboardData(text: code));
              SnackbarHelper.showSuccess(
                context,
                AppStrings.groupCodeCopiedMessage(code),
              );
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final double splitTop = constraints.maxHeight * (5 / 9);
          final double sheetTop = switch (_sessionsState) {
            SessionsSheetState.expanded => 0,
            SessionsSheetState.half => splitTop,
            SessionsSheetState.collapsed =>
              constraints.maxHeight - collapsedHeight,
          };
          final double leaderboardBottom = isCollapsed
              ? collapsedHeight
              : constraints.maxHeight - splitTop;

          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeInOutCubic,
                top: 0,
                left: 0,
                right: 0,
                bottom: leaderboardBottom,
                child: LeaderboardSection(
                  leaderboard: leaderboard,
                  sortMode: groupProvider.leaderboardSortMode,
                  onToggleSortMode: groupProvider.toggleLeaderboardSortMode,
                ),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeInOutCubic,
                top: sheetTop,
                left: 0,
                right: 0,
                bottom: 0,
                child: SessionsSection(
                  sessions: sessions,
                  members: members,
                  sheetState: _sessionsState,
                  onStateChanged: (nextState) {
                    setState(() {
                      _sessionsState = nextState;
                    });
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: isExpanded
          ? null
          : AnimatedPadding(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOutCubic,
              padding: EdgeInsets.only(bottom: isCollapsed ? collapsedHeight : 0),
              child: FloatingActionButton.extended(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const SessionEditorScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text(AppStrings.newSessionButton),
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
    );
  }
}
