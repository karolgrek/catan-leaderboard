import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../constants/app_strings.dart';
import '../../models/group_model.dart';
import '../../models/session_model.dart';
import '../../models/user_model.dart';
import '../../providers/group_provider.dart';
import '../../utils/leaderboard_calculator.dart';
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
    final screenState = context.select<GroupProvider,
        ({bool isLoading, GroupModel? activeGroup})>(
      (gp) => (isLoading: gp.isLoading, activeGroup: gp.activeGroup),
    );
    final group = screenState.activeGroup;

    if (screenState.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (group == null) {
      return const GroupSelectionScreen();
    }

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
          final double totalHeight = constraints.maxHeight;
          final double splitTop = totalHeight * (5 / 9);
          final double sheetTop = switch (_sessionsState) {
            SessionsSheetState.expanded => 0.0,
            SessionsSheetState.half => splitTop,
            SessionsSheetState.collapsed => totalHeight - collapsedHeight,
          };
          final double leaderboardBottom =
              isCollapsed ? collapsedHeight : totalHeight - splitTop;
          final double slideFractionY =
              totalHeight > 0 ? (sheetTop / totalHeight) : 0.0;

          return ClipRect(
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeInOutCubic,
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: leaderboardBottom,
                  child: Selector<
                      GroupProvider,
                      ({
                        List<Map<String, dynamic>> leaderboard,
                        LeaderboardSortMode sortMode,
                      })>(
                    selector: (_, gp) => (
                      leaderboard: gp.getLeaderboard(),
                      sortMode: gp.leaderboardSortMode,
                    ),
                    builder: (context, data, _) {
                      return LeaderboardSection(
                        leaderboard: data.leaderboard,
                        sortMode: data.sortMode,
                        onToggleSortMode:
                            context.read<GroupProvider>().toggleLeaderboardSortMode,
                      );
                    },
                  ),
                ),
                // Keep SessionsSection at a fixed height and slide via GPU
                // transform so the map never relayouts per animation frame.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: totalHeight,
                  child: AnimatedSlide(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeInOutCubic,
                    offset: Offset(0, slideFractionY),
                    child: Selector<
                        GroupProvider,
                        ({
                          List<SessionModel> sessions,
                          List<UserModel> members,
                        })>(
                      selector: (_, gp) => (
                        sessions: gp.sessions,
                        members: gp.groupMembers,
                      ),
                      builder: (context, data, _) {
                        return SessionsSection(
                          sessions: data.sessions,
                          members: data.members,
                          sheetState: _sessionsState,
                          bottomInset: sheetTop,
                          onStateChanged: (nextState) {
                            setState(() {
                              _sessionsState = nextState;
                            });
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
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
