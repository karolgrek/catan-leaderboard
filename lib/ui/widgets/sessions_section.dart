import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../constants/app_strings.dart';
import '../../models/session_model.dart';
import '../../models/user_model.dart';
import '../../utils/date_formatters.dart';
import '../screens/session_detail_screen.dart';
import 'catan_world_map.dart';

enum SessionsSheetState {
  collapsed,
  half,
  expanded,
}

class SessionsSection extends StatefulWidget {
  static const double collapsedHeight = 68.0;

  final List<SessionModel> sessions;
  final List<UserModel> members;
  final SessionsSheetState sheetState;
  final double bottomInset;
  final ValueChanged<SessionsSheetState>? onStateChanged;

  const SessionsSection({
    super.key,
    required this.sessions,
    this.members = const [],
    this.sheetState = SessionsSheetState.half,
    this.bottomInset = 0.0,
    this.onStateChanged,
  });

  @override
  State<SessionsSection> createState() => _SessionsSectionState();
}

class _SessionsSectionState extends State<SessionsSection> {
  bool _isExpanded = false;
  bool _isWorldView = true;
  double _dragDeltaY = 0;

  bool get _isFullScreen => widget.sheetState == SessionsSheetState.expanded;
  bool get _isCollapsed => widget.sheetState == SessionsSheetState.collapsed;

  void _stepUp() {
    final callback = widget.onStateChanged;
    if (callback == null) return;
    switch (widget.sheetState) {
      case SessionsSheetState.collapsed:
        callback(SessionsSheetState.half);
        break;
      case SessionsSheetState.half:
        callback(SessionsSheetState.expanded);
        break;
      case SessionsSheetState.expanded:
        break;
    }
  }

  void _stepDown() {
    final callback = widget.onStateChanged;
    if (callback == null) return;
    switch (widget.sheetState) {
      case SessionsSheetState.expanded:
        callback(SessionsSheetState.half);
        break;
      case SessionsSheetState.half:
        callback(SessionsSheetState.collapsed);
        break;
      case SessionsSheetState.collapsed:
        break;
    }
  }

  void _handleHeaderTap() {
    final callback = widget.onStateChanged;
    if (callback == null) return;
    switch (widget.sheetState) {
      case SessionsSheetState.collapsed:
        callback(SessionsSheetState.half);
        break;
      case SessionsSheetState.half:
        callback(SessionsSheetState.expanded);
        break;
      case SessionsSheetState.expanded:
        callback(SessionsSheetState.half);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = widget.sessions;
    const int maxInitialItems = AppConstants.initialDisplayedSessionsCount;
    final bool hasMore = sessions.length > maxInitialItems;

    final displayedSessions = _isExpanded || _isFullScreen || !hasMore
        ? sessions
        : sessions.take(maxInitialItems).toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.drawerSurface.withValues(alpha: 0.96),
        borderRadius: _isFullScreen
            ? BorderRadius.zero
            : const BorderRadius.only(
                topLeft: Radius.circular(AppConstants.drawerTopRadius),
                topRight: Radius.circular(AppConstants.drawerTopRadius),
              ),
        border: _isFullScreen
            ? null
            : const Border(
                top: BorderSide(color: AppColors.drawerBorder, width: 1.5),
              ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MouseRegion(
            cursor: widget.onStateChanged != null
                ? SystemMouseCursors.click
                : MouseCursor.defer,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleHeaderTap,
              onVerticalDragStart: (_) => _dragDeltaY = 0,
              onVerticalDragUpdate: (details) {
                _dragDeltaY += details.primaryDelta ?? 0;
              },
              onVerticalDragEnd: (details) {
                if (widget.onStateChanged == null) return;
                final velocity = details.primaryVelocity ?? 0;
                if (velocity < -150) {
                  _stepUp();
                } else if (velocity > 150) {
                  _stepDown();
                } else if (_dragDeltaY < -35) {
                  _stepUp();
                } else if (_dragDeltaY > 35) {
                  _stepDown();
                }
                _dragDeltaY = 0;
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 16, 8),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppColors.drawerBorder,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.history,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppStrings.sessionsTitle,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                        ),
                        if (!_isCollapsed) ...[
                          _ViewModeToggle(
                            isWorldView: _isWorldView,
                            onSelectWorld: (world) {
                              setState(() {
                                _isWorldView = world;
                              });
                            },
                          ),
                          const SizedBox(width: 4),
                        ],
                        if (widget.onStateChanged != null) ...[
                          if (!_isCollapsed)
                            _HeaderArrowButton(
                              icon: Icons.keyboard_arrow_down,
                              tooltip: _isFullScreen
                                  ? AppStrings.splitSessionsTooltip
                                  : AppStrings.collapseSessionsTooltip,
                              onTap: _stepDown,
                            ),
                          if (!_isFullScreen)
                            _HeaderArrowButton(
                              icon: Icons.keyboard_arrow_up,
                              tooltip: _isCollapsed
                                  ? AppStrings.showSessionsTooltip
                                  : AppStrings.expandSessionsTooltip,
                              onTap: _stepUp,
                            ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: IgnorePointer(
                ignoring: _isCollapsed,
                child: AnimatedOpacity(
                  opacity: _isCollapsed ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  child: sessions.isEmpty
                      ? const Center(child: Text(AppStrings.noSessionsRecorded))
                      : _isWorldView
                          ? CatanWorldMap(
                              sessions: sessions,
                              members: widget.members,
                              isFullScreen: _isFullScreen,
                              bottomInset: widget.bottomInset,
                              onRequestExpand: widget.onStateChanged == null
                                  ? null
                                  : () => widget.onStateChanged!(
                                        SessionsSheetState.expanded,
                                      ),
                            )
                          : ListView.builder(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                widget.bottomInset + 16,
                              ),
                              itemCount: displayedSessions.length +
                                  (hasMore && !_isExpanded && !_isFullScreen
                                      ? 1
                                      : 0),
                              itemBuilder: (context, index) {
                                if (hasMore &&
                                    !_isExpanded &&
                                    !_isFullScreen &&
                                    index == displayedSessions.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                      horizontal: 16.0,
                                    ),
                                    child: TextButton.icon(
                                      onPressed: () {
                                        if (widget.onStateChanged != null &&
                                            !_isFullScreen) {
                                          widget.onStateChanged!(
                                            SessionsSheetState.expanded,
                                          );
                                        } else {
                                          setState(() {
                                            _isExpanded = true;
                                          });
                                        }
                                      },
                                      icon: const Icon(Icons.expand_more),
                                      label: const Text(
                                        AppStrings.showMoreButton,
                                      ),
                                      style: TextButton.styleFrom(
                                        backgroundColor:
                                            AppColors.chitBackground,
                                        foregroundColor: AppColors.textPrimary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            AppConstants.cardBorderRadius,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }

                                final session = displayedSessions[index];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  color: session.isActive
                                      ? Colors.green.shade50
                                      : AppColors.surfaceWhite,
                                  elevation: session.isActive ? 2 : 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppConstants.cardBorderRadius,
                                    ),
                                    side: session.isActive
                                        ? const BorderSide(
                                            color: AppColors.activeGreen,
                                            width: 1.2,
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
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: session.isActive
                                            ? AppColors.activeGreen
                                                .withValues(alpha: 0.2)
                                            : AppColors.chitBackground,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        session.isActive
                                            ? Icons.play_arrow
                                            : Icons.check,
                                        color: session.isActive
                                            ? AppColors.activeGreen
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                    title: Text(
                                      DateFormatter.toReadableDate(
                                        session.date,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    subtitle: Text(
                                      AppStrings.roundsRecordedCount(
                                        session.rounds.length,
                                      ),
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right,
                                      color: AppColors.textSecondary,
                                    ),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => SessionDetailScreen(
                                            session: session,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderArrowButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _HeaderArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(
              icon,
              size: 24,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewModeToggle extends StatelessWidget {
  final bool isWorldView;
  final ValueChanged<bool> onSelectWorld;

  const _ViewModeToggle({
    required this.isWorldView,
    required this.onSelectWorld,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.chitBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.chitBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleOption(
            icon: Icons.map_outlined,
            tooltip: AppStrings.worldMapViewTooltip,
            selected: isWorldView,
            onTap: () => onSelectWorld(true),
          ),
          _ToggleOption(
            icon: Icons.view_list_outlined,
            tooltip: AppStrings.listViewTooltip,
            selected: !isWorldView,
            onTap: () => onSelectWorld(false),
          ),
        ],
      ),
    );
  }
}

class _ToggleOption extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  const _ToggleOption({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryBrick : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            icon,
            size: 16,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
