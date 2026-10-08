import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import '../dashboard_shell.dart' show heroSearchFocusTriggerProvider;
import '../../services/search_service.dart';
import '../../services/search_history_service.dart';
import '../../services/local_omnisearch_engine.dart';
import '../../providers/auth_provider.dart';
import '../../providers/employees_provider.dart';
import '../../models/user_model.dart';
import '../../utils/workspace_utils.dart';
import '../dialogs/employee_profile_modal.dart';

// ─────────────────────────────────────────────────────────────
// Desktop Command Palette Quick Search Bar
// Reusable, modular, fully-animated Fluent search experience.
// ─────────────────────────────────────────────────────────────

class QuickSearchBar extends ConsumerStatefulWidget {
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final List<Map<String, dynamic>> searchItems;
  final bool dropdownOutsideBanner;

  const QuickSearchBar({
    super.key,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onChanged,
    required this.onClear,
    required this.searchItems,
    this.dropdownOutsideBanner = false,
  });

  @override
  ConsumerState<QuickSearchBar> createState() => _QuickSearchBarState();
}

class _QuickSearchBarState extends ConsumerState<QuickSearchBar>
    with TickerProviderStateMixin {
  bool _isHovered = false;
  int _selectedIndex = -1;
  bool _isLoading = false;
  bool _isPopupOpen = false;
  bool _wasOpenOnPointerDown = false;

  // ── Search Engine State ──
  Timer? _debounce;
  int _searchGeneration = 0;
  List<Map<String, dynamic>> _localResults = [];
  List<Map<String, dynamic>> _backendResults = [];
  List<String> _recentSearches = [];

  late final AnimationController _suffixAnimController;
  late final Animation<double> _chipFadeAnim;
  late final Animation<double> _closeScaleFadeAnim;

  late final AnimationController _panelController;
  late final Animation<double> _panelSizeAnim;
  late final Animation<Offset> _panelSlideAnim;
  late final Animation<double> _panelScaleAnim;
  late final Animation<double> _panelFadeAnim;

  static const Color _accent = Color(0xFF4F46E5);
  static const double _pillWidth = 580;
  static const Duration _panelDuration = Duration(milliseconds: 400);
  static const Duration _pillDuration = Duration(milliseconds: 300);

  final List<Map<String, dynamic>> _adminQuickActions = [
    {
      'label': 'Add Employee',
      'icon': LucideIcons.userPlus,
      'route': '/admin/employees',
    },
    {
      'label': 'Add Lead',
      'icon': LucideIcons.userCheck,
      'route': '/admin/leads',
    },
    {
      'label': 'Create Project',
      'icon': LucideIcons.folderPlus,
      'route': '/admin/projects',
    },
    {
      'label': 'View Tasks',
      'icon': LucideIcons.checkSquare,
      'route': '/admin/tasks',
    },
  ];

  final List<Map<String, dynamic>> _employeeQuickActions = [
    {
      'label': 'My Tasks',
      'icon': LucideIcons.checkSquare,
      'route': '/employee/tasks',
    },
    {
      'label': 'My Projects',
      'icon': LucideIcons.folder,
      'route': '/employee/projects',
    },
    {
      'label': 'My Leads',
      'icon': LucideIcons.userCheck,
      'route': '/employee/leads',
    },
    {
      'label': 'Apply Leave',
      'icon': LucideIcons.calendarOff,
      'route': '/employee/leave',
    },
  ];

  @override
  void initState() {
    super.initState();
    widget.searchFocusNode.addListener(_onFocusChange);
    _loadRecentSearches();

    // ── Panel Animation Controller ──
    _panelController = AnimationController(
      vsync: this,
      duration: _panelDuration,
      reverseDuration: _panelDuration,
    );

    final panelCurve = CurvedAnimation(
      parent: _panelController,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );

    _panelSizeAnim = panelCurve;
    _panelSlideAnim = Tween<Offset>(
      begin: const Offset(0, -0.06),
      end: Offset.zero,
    ).animate(panelCurve);

    _panelScaleAnim = Tween<double>(begin: 0.96, end: 1.0).animate(panelCurve);
    _panelFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(panelCurve);

    // ── Suffix Icon Controller ──
    _suffixAnimController = AnimationController(
      vsync: this,
      duration: _pillDuration,
      reverseDuration: _pillDuration,
    );

    _chipFadeAnim = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _suffixAnimController, curve: Curves.easeInOut),
    );

    _closeScaleFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _suffixAnimController, curve: Curves.easeOutBack),
    );
  }

  void _onFocusChange() {
    if (mounted) {
      if (widget.searchFocusNode.hasFocus && !_isPopupOpen) {
        _isPopupOpen = true;
      }
      setState(() {
        if (!widget.searchFocusNode.hasFocus) _selectedIndex = -1;
      });
      _syncAnimations();
    }
  }

  @override
  void didUpdateWidget(QuickSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery) {
      if (widget.searchQuery.isNotEmpty && !_isPopupOpen) {
        _isPopupOpen = true;
      }
      _executeSearch(widget.searchQuery);
      _syncAnimations();
    }
  }

  void _syncAnimations() {
    if (_isOpen) {
      _suffixAnimController.forward();
      _panelController.forward();
    } else {
      _suffixAnimController.reverse();
      _panelController.reverse();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.searchFocusNode.removeListener(_onFocusChange);
    _suffixAnimController.dispose();
    _panelController.dispose();
    super.dispose();
  }

  // ── Load recent searches from SharedPreferences ──
  Future<void> _loadRecentSearches() async {
    final history = await SearchHistoryService().getRecentSearches();
    if (mounted) {
      setState(() {
        _recentSearches = history;
      });
    }
  }

  // ── Save search to history ──
  Future<void> _saveSearchHistory(String query) async {
    final updated = await SearchHistoryService().addSearch(query);
    if (mounted) {
      setState(() {
        _recentSearches = updated;
      });
    }
  }

  // ── Remove single search item ──
  Future<void> _removeRecentSearch(String term) async {
    if (mounted) {
      setState(() {
        _recentSearches = _recentSearches.where((s) => s != term).toList();
      });
    }
    await SearchHistoryService().removeSearch(term);
    if (mounted && !widget.searchFocusNode.hasFocus) {
      widget.searchFocusNode.requestFocus();
    }
  }

  // ── Clear all search history ──
  Future<void> _clearAllRecentSearches() async {
    if (mounted) {
      setState(() {
        _recentSearches = [];
      });
    }
    await SearchHistoryService().clearAllSearches();
    if (mounted && !widget.searchFocusNode.hasFocus) {
      widget.searchFocusNode.requestFocus();
    }
  }

  // ── Hybrid Instant Local Search + Debounced Server Query ──
  void _executeSearch(String q) {
    final trimmed = q.trim();
    if (trimmed.isEmpty) {
      _debounce?.cancel();
      if (mounted) {
        setState(() {
          _localResults = [];
          _backendResults = [];
          _isLoading = false;
          _selectedIndex = -1;
        });
      }
      return;
    }

    final user = ref.read(currentUserProvider).asData?.value;
    final isAdmin = (user?.role ?? '').toUpperCase() == 'ADMIN';

    // 1. Instant local search (0ms latency from Riverpod state)
    final local = LocalOmnisearchEngine.search(
      ref: ref,
      query: trimmed,
      isAdmin: isAdmin,
    );

    if (mounted) {
      setState(() {
        _localResults = local;
        _isLoading = true;
        _selectedIndex = -1;
      });
    }

    // 2. Debounced query to backend (250ms) to enrich with deeper server database data
    _debounce?.cancel();
    final generation = ++_searchGeneration;
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _fetchBackendResults(trimmed, isAdmin, generation);
    });
  }

  Future<void> _fetchBackendResults(
      String q, bool isAdmin, int generation) async {
    if (!mounted) return;

    try {
      final results = await SearchService().search(q, isAdmin: isAdmin);

      // Stale response guard
      if (!mounted || generation != _searchGeneration) return;

      setState(() {
        _backendResults = results;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted && generation == _searchGeneration) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  bool get _isOpen => _isPopupOpen;

  void _openSearch() {
    if (!_isPopupOpen) {
      if (mounted) {
        setState(() {
          _isPopupOpen = true;
        });
        _syncAnimations();
      }
    }
    if (!widget.searchFocusNode.hasFocus) {
      widget.searchFocusNode.requestFocus();
    }
  }

  // ── Keyboard Navigation Handler ──
  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final flatList = _getFlattenedSelectableItems();

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (flatList.isNotEmpty) {
        setState(() {
          _selectedIndex = (_selectedIndex + 1) % flatList.length;
        });
        return KeyEventResult.handled;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (flatList.isNotEmpty) {
        setState(() {
          _selectedIndex =
              (_selectedIndex - 1 + flatList.length) % flatList.length;
        });
        return KeyEventResult.handled;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.enter) {
      if (_selectedIndex >= 0 && _selectedIndex < flatList.length) {
        final selected = flatList[_selectedIndex];
        _onSelectRoute(selected['route'] as String);
        return KeyEventResult.handled;
      }
    } else if (event.logicalKey == LogicalKeyboardKey.escape) {
      _closeSearch();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  List<Map<String, dynamic>> _getVisibleQuickActions(bool isAdmin) {
    return isAdmin ? _adminQuickActions : _employeeQuickActions;
  }

  List<Map<String, dynamic>> _getFlattenedSelectableItems() {
    if (widget.searchQuery.isEmpty) {
      final user = ref.read(currentUserProvider).asData?.value;
      final isAdmin = (user?.role ?? '').toUpperCase() == 'ADMIN';
      return _getVisibleQuickActions(isAdmin)
          .map((a) => {'title': a['label'], 'route': a['route']})
          .toList();
    } else {
      final q = widget.searchQuery.toLowerCase().trim();
      final staticMatches = widget.searchItems.where((item) {
        final title = (item['title'] as String).toLowerCase();
        final sub = (item['subtitle'] as String? ?? '').toLowerCase();
        return title.contains(q) || sub.contains(q);
      }).toList();

      final combined = <Map<String, dynamic>>[...staticMatches];
      final seenKeys = <String>{};

      for (final item in [..._localResults, ..._backendResults]) {
        final key = '${item['category']}_${item['title']}_${item['route']}';
        if (!seenKeys.contains(key)) {
          seenKeys.add(key);
          combined.add(item);
        }
      }

      return combined;
    }
  }

  Future<void> _onSelectRoute(String route) async {
    if (widget.searchController.text.trim().isNotEmpty) {
      _saveSearchHistory(widget.searchController.text.trim());
    }
    _closeSearch();

    if (route.startsWith('employee_modal:')) {
      final empId = route.replaceFirst('employee_modal:', '');
      final employees = ref.read(employeesProvider);
      final emp = employees.where((e) => e.id == empId).firstOrNull;

      UserModel? fullUser;
      if (empId.isNotEmpty) {
        try {
          fullUser = await ref.read(authServiceProvider).getUserDetails(empId);
        } catch (_) {}
      }

      final String resolvedEmpId = (emp?.employeeId != null && emp!.employeeId.trim().isNotEmpty)
          ? emp.employeeId.trim()
          : (empId.toUpperCase().startsWith('EMP')
              ? empId
              : 'EMP-');

      final fallbackUser = UserModel(
        uid: empId,
        employeeId: resolvedEmpId,
        name: emp?.name ?? 'Teammate',
        email: emp?.email ?? '',
        phone: emp?.phone ?? '',
        role: emp?.role ?? 'Employee',
        department: emp?.department ?? '',
        designation: emp?.designation ?? '',
        joiningDate: emp?.joinDate.toIso8601String() ?? '',
        dob: emp?.dob,
        about: emp?.about,
        profileImageUrl: emp?.profileImageUrl,
        skills: emp?.skills ?? const [],
        socialLinkedin: emp?.socialLinkedin,
        socialGithub: emp?.socialGithub,
        socialInstagram: emp?.socialInstagram,
      );

      final modalUser = (fullUser != null &&
              fullUser.employeeId != null &&
              fullUser.employeeId!.trim().isNotEmpty &&
              fullUser.employeeId!.trim() != '—')
          ? fullUser
          : (fullUser != null
              ? UserModel(
                  uid: fullUser.uid,
                  employeeId: resolvedEmpId,
                  name: fullUser.name,
                  email: fullUser.email,
                  phone: fullUser.phone,
                  role: fullUser.role,
                  department: fullUser.department,
                  designation: fullUser.designation,
                  joiningDate: fullUser.joiningDate,
                  dob: fullUser.dob,
                  about: fullUser.about,
                  education: fullUser.education,
                  experience: fullUser.experience,
                  profileImageUrl: fullUser.profileImageUrl,
                  skills: fullUser.skills,
                  socialLinkedin: fullUser.socialLinkedin,
                  socialGithub: fullUser.socialGithub,
                  socialInstagram: fullUser.socialInstagram,
                  status: fullUser.status,
                )
              : fallbackUser);

      if (mounted) {
        showWorkspaceDialog(
          context: context,
          builder: (_) => EmployeeProfileModal(user: modalUser),
        );
      }
      return;
    }

    // Role-safe navigation: if employee, never allow /admin routes
    final user = ref.read(currentUserProvider).asData?.value;
    final isAdmin = (user?.role ?? '').toUpperCase() == 'ADMIN';
    if (!isAdmin && route.startsWith('/admin/')) {
      return;
    }

    if (mounted) {
      context.go(route);
    }
  }

  void _closeSearch() {
    _debounce?.cancel();
    _searchGeneration++;
    if (_isPopupOpen) {
      if (mounted) {
        setState(() {
          _isPopupOpen = false;
          _selectedIndex = -1;
          _localResults = [];
          _backendResults = [];
          _isLoading = false;
        });
        _syncAnimations();
      }
    }
    if (widget.searchFocusNode.hasFocus) {
      widget.searchFocusNode.unfocus();
    }
    if (widget.searchQuery.isNotEmpty) {
      widget.onClear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider).asData?.value;
    final isAdmin = (user?.role ?? '').toUpperCase() == 'ADMIN';

    // Listen to global Ctrl+K focus trigger
    ref.listen<int>(heroSearchFocusTriggerProvider, (prev, next) {
      if (next > 0) {
        _openSearch();
      }
    });

    return Focus(
      onKeyEvent: _handleKeyEvent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Search Pill (100% Unchanged Design) ──
          _buildSearchPill(context, isDark),

          // ── Inline Animated Command Palette Recommendation Panel ──
          AnimatedBuilder(
            animation: _panelController,
            builder: (context, child) {
              if (_panelController.isDismissed && !_isOpen) {
                return const SizedBox.shrink();
              }

              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizeTransition(
                  sizeFactor: _panelSizeAnim,
                  alignment: Alignment.topCenter,
                  child: SlideTransition(
                    position: _panelSlideAnim,
                    child: ScaleTransition(
                      scale: _panelScaleAnim,
                      child: FadeTransition(
                        opacity: _panelFadeAnim,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: SearchRecommendationPanel(
              width: _pillWidth,
              isDark: isDark,
              isAdmin: isAdmin,
              isLoading: _isLoading && _localResults.isEmpty,
              searchQuery: widget.searchQuery,
              searchItems: widget.searchItems,
              recentSearches: _recentSearches,
              quickActions: _getVisibleQuickActions(isAdmin),
              localResults: _localResults,
              backendResults: _backendResults,
              selectedIndex: _selectedIndex,
              onSelectRoute: _onSelectRoute,
              onClearSearch: _closeSearch,
              onSelectRecent: (term) {
                widget.searchController.text = term;
                widget.onChanged(term);
                _executeSearch(term);
              },
              onRemoveRecent: _removeRecentSearch,
              onClearAllRecent: _clearAllRecentSearches,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchPill(BuildContext context, bool isDark) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        _wasOpenOnPointerDown = _isPopupOpen;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) {
          if (mounted) setState(() => _isHovered = true);
        },
        onExit: (_) {
          if (mounted) setState(() => _isHovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_wasOpenOnPointerDown) {
              if (widget.searchQuery.isEmpty) {
                _closeSearch();
              }
            } else {
              _openSearch();
            }
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOutCubic,
                width: _pillWidth,
                height: 50,
                decoration: BoxDecoration(
                  // Theme-aware search pill: Pure solid white (Colors.white) in light mode, dark navy glass in dark mode
                  color: isDark
                      ? const Color(0xFF0F172A).withValues(
                          alpha: _isOpen ? 0.75 : (_isHovered ? 0.68 : 0.60),
                        )
                      : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _isOpen
                        ? (isDark
                            ? Colors.white.withValues(alpha: 0.65)
                            : _accent)
                        : (isDark
                            ? Colors.white.withValues(alpha: 0.22)
                            : Colors.grey.withValues(alpha: 0.25)),
                    width: _isOpen ? 1.5 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _isOpen ? 0.16 : (_isHovered ? 0.12 : 0.08),
                      ),
                      blurRadius: _isOpen ? 20 : (_isHovered ? 14 : 8),
                      spreadRadius: _isOpen ? 0 : -1,
                      offset: const Offset(0, 4),
                    ),
                    if (_isOpen)
                      BoxShadow(
                        color: _accent.withValues(alpha: 0.25),
                        blurRadius: 18,
                        spreadRadius: -2,
                        offset: const Offset(0, 2),
                      ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Search Icon with smooth color transition
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_isPopupOpen) {
                            _closeSearch();
                          } else {
                            _openSearch();
                          }
                        },
                        child: Icon(
                          LucideIcons.search,
                          size: 18,
                          color: _isOpen
                              ? _accent
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF475569)),
                        ),
                      ),

                      const SizedBox(width: 12),

                      // TextField (Fills full vertical height of the search pill)
                      Expanded(
                        child: TextField(
                          controller: widget.searchController,
                          focusNode: widget.searchFocusNode,
                          onChanged: (val) {
                            if (!_isPopupOpen) {
                              setState(() => _isPopupOpen = true);
                              _syncAnimations();
                            }
                            widget.onChanged(val);
                            _executeSearch(val);
                          },
                          scrollPadding: EdgeInsets.zero,
                          onTap: () {
                            if (_wasOpenOnPointerDown) {
                              if (widget.searchQuery.isEmpty) {
                                _closeSearch();
                              }
                            } else {
                              _openSearch();
                            }
                          },
                          style: TextStyle(
                            color:
                                isDark ? Colors.white : const Color(0xFF1E293B),
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.1,
                          ),
                          cursorColor: isDark ? Colors.white : _accent,
                          cursorWidth: 1.5,
                          decoration: InputDecoration(
                            filled: false,
                            fillColor: Colors.transparent,
                            hoverColor: Colors.transparent,
                            focusColor: Colors.transparent,
                            hintText: 'Search employees, leads, projects...',
                            hintStyle: TextStyle(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.60)
                                  : const Color(0xFF64748B),
                              fontSize: 14.5,
                              fontWeight: FontWeight.w400,
                            ),
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            isDense: false,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Suffix Stack: Synchronized Ctrl+K FadeOut & Close Button FadeIn/ScaleIn
                      SizedBox(
                        height: 30,
                        child: Stack(
                          alignment: Alignment.centerRight,
                          children: [
                            // Ctrl + K Badge (Fades out on focus/query)
                            FadeTransition(
                              opacity: _chipFadeAnim,
                              child: const KeyboardShortcutChip(
                                label: 'Ctrl + K',
                              ),
                            ),

                            // Close (X) Button (Fades & Scales in on focus/query)
                            FadeTransition(
                              opacity: _closeScaleFadeAnim,
                              child: ScaleTransition(
                                scale: _closeScaleFadeAnim,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'ESC',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white54
                                            : const Color(0xFF94A3B8),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _CloseButton(onTap: _closeSearch),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );  }
}

// ─────────────────────────────────────────────────────────────
// Keyboard Shortcut Chip (Ctrl + K)
// ─────────────────────────────────────────────────────────────

class KeyboardShortcutChip extends StatelessWidget {
  final String label;

  const KeyboardShortcutChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.black.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.15)
              : Colors.black.withValues(alpha: 0.12),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white70 : Colors.black.withValues(alpha: 0.50),
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Close Button (X)
// ─────────────────────────────────────────────────────────────

class _CloseButton extends StatefulWidget {
  final VoidCallback onTap;

  const _CloseButton({required this.onTap});

  @override
  State<_CloseButton> createState() => _CloseButtonState();
}

class _CloseButtonState extends State<_CloseButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _isHovered
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.20)
                    : Colors.black.withValues(alpha: 0.12))
                : (isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.06)),
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.x,
            size: 13,
            color: isDark
                ? Colors.white.withValues(alpha: 0.80)
                : Colors.black.withValues(alpha: 0.60),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Search Recommendation Panel (Desktop Command Palette)
// ─────────────────────────────────────────────────────────────

class SearchRecommendationPanel extends StatelessWidget {
  final double width;
  final bool isDark;
  final bool isAdmin;
  final bool isLoading;
  final String searchQuery;
  final List<Map<String, dynamic>> searchItems;
  final List<String> recentSearches;
  final List<Map<String, dynamic>> quickActions;
  final List<Map<String, dynamic>> localResults;
  final List<Map<String, dynamic>> backendResults;
  final int selectedIndex;
  final ValueChanged<String> onSelectRoute;
  final VoidCallback onClearSearch;
  final ValueChanged<String> onSelectRecent;
  final ValueChanged<String> onRemoveRecent;
  final VoidCallback onClearAllRecent;

  const SearchRecommendationPanel({
    super.key,
    required this.width,
    required this.isDark,
    required this.isAdmin,
    required this.isLoading,
    required this.searchQuery,
    required this.searchItems,
    required this.recentSearches,
    required this.quickActions,
    required this.localResults,
    required this.backendResults,
    required this.selectedIndex,
    required this.onSelectRoute,
    required this.onClearSearch,
    required this.onSelectRecent,
    required this.onRemoveRecent,
    required this.onClearAllRecent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      constraints: const BoxConstraints(maxHeight: 400),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.80)
            : Colors.white.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.15)
              : Colors.black.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.12),
            blurRadius: 24,
            spreadRadius: -2,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: Colors.transparent,
          child: isLoading
              ? const SearchLoadingSkeleton()
              : searchQuery.isEmpty
                  ? _buildDefaultState()
                  : _buildLiveResultsState(context),
        ),
      ),
    );
  }

  // ── 1. Default State (Recent Searches + Quick Actions) ──
  Widget _buildDefaultState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Recent Searches Section with Clear All
          RecentSearchSection(
            isDark: isDark,
            recentItems: recentSearches,
            onSelect: onSelectRecent,
            onRemove: onRemoveRecent,
            onClearAll: onClearAllRecent,
          ),

          if (recentSearches.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(
              height: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFF1F5F9),
            ),
            const SizedBox(height: 16),
          ],

          // Quick Actions Section
          _QuickActionsSection(
            isDark: isDark,
            actions: quickActions,
            selectedIndex: selectedIndex,
            onSelectAction: onSelectRoute,
          ),
        ],
      ),
    );
  }

  // ── 2. Live Results State (Grouped Results or Empty State) ──
  Widget _buildLiveResultsState(BuildContext context) {
    final query = searchQuery.toLowerCase().trim();
    final tokens =
        query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    // Grouping
    final Map<String, List<Map<String, dynamic>>> grouped = {};

    // Static Navigation Pages
    for (final item in searchItems) {
      final title = (item['title'] as String).toLowerCase();
      final sub = (item['subtitle'] as String? ?? '').toLowerCase();
      bool matches = tokens.isNotEmpty &&
          tokens.every((t) => title.contains(t) || sub.contains(t));
      if (matches) {
        grouped.putIfAbsent('PAGES', () => []).add(item);
      }
    }

    // Merge Local results + Backend results with deduplication
    final seen = <String>{};
    for (final item in [...localResults, ...backendResults]) {
      final key = '${item['category']}_${item['title']}_${item['route']}';
      if (!seen.contains(key)) {
        seen.add(key);
        final cat = item['category'] as String? ?? 'RESULTS';
        grouped.putIfAbsent(cat, () => []).add(item);
      }
    }

    if (grouped.isEmpty) {
      return SearchEmptyState(
        query: searchQuery,
        isDark: isDark,
        onClear: onClearSearch,
      );
    }

    // Preferred category display order
    const order = [
      'PAGES',
      'EMPLOYEES',
      'PROJECTS',
      'LEADS',
      'TASKS',
      'PAYMENTS & CLIENTS',
      'LEAVES',
      'DOCUMENTS & FILES',
      'NOTIFICATIONS',
      'RESULTS',
    ];

    final sortedEntries = grouped.entries.toList()
      ..sort((a, b) {
        final ai = order.indexOf(a.key);
        final bi = order.indexOf(b.key);
        return (ai < 0 ? 999 : ai).compareTo(bi < 0 ? 999 : bi);
      });

    int currentIndexTracker = 0;

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(12),
      children: sortedEntries.map((entry) {
        final groupTitle = entry.key;
        final allCategoryItems = entry.value;
        // Limit items per category to top 4 for neat, compact layout
        final items = allCategoryItems.take(4).toList();

        return SearchResultGroup(
          title: '$groupTitle (${allCategoryItems.length})',
          isDark: isDark,
          children: items.map((item) {
            final itemIndex = currentIndexTracker++;
            final isSelected = itemIndex == selectedIndex;

            return SearchResultTile(
              icon: item['icon'] as IconData? ?? LucideIcons.chevronRight,
              title: item['title'] as String,
              subtitle: item['subtitle'] as String? ?? '',
              category: item['category'] as String?,
              query: query,
              isSelected: isSelected,
              isDark: isDark,
              onTap: () => onSelectRoute(item['route'] as String),
            );
          }).toList(),
        );
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Recent Search Section (With Clear All + Individual Remove)
// ─────────────────────────────────────────────────────────────

class RecentSearchSection extends StatelessWidget {
  final bool isDark;
  final List<String> recentItems;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onRemove;
  final VoidCallback onClearAll;

  const RecentSearchSection({
    super.key,
    required this.isDark,
    required this.recentItems,
    required this.onSelect,
    required this.onRemove,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    if (recentItems.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              LucideIcons.history,
              size: 13,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            const SizedBox(width: 8),
            Text(
              'No recent searches. Try searching for projects, employees, or leads.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.history,
                  size: 13,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
                const SizedBox(width: 6),
                Text(
                  'RECENT SEARCHES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
            // Clear All Button
            GestureDetector(
              onTap: onClearAll,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Text(
                  'Clear all',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFF818CF8)
                        : const Color(0xFF4F46E5),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: recentItems.map((term) {
            return _RecentChip(
              label: term,
              isDark: isDark,
              onTap: () => onSelect(term),
              onRemove: () => onRemove(term),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _RecentChip extends StatefulWidget {
  final String label;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _RecentChip({
    required this.label,
    required this.isDark,
    required this.onTap,
    required this.onRemove,
  });

  @override
  State<_RecentChip> createState() => _RecentChipState();
}

class _RecentChipState extends State<_RecentChip> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.only(left: 10, right: 6, top: 4, bottom: 4),
          decoration: BoxDecoration(
            color: _isHovered
                ? const Color(0xFF4F46E5).withValues(alpha: 0.12)
                : (widget.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF4F46E5).withValues(alpha: 0.40)
                  : (widget.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFE2E8F0)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.arrowUpLeft,
                size: 11,
                color: _isHovered
                    ? const Color(0xFF4F46E5)
                    : (widget.isDark
                        ? Colors.white60
                        : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _isHovered
                      ? const Color(0xFF4F46E5)
                      : (widget.isDark
                          ? Colors.white
                          : const Color(0xFF1E293B)),
                ),
              ),
              const SizedBox(width: 6),
              // Remove Single Search Item
              GestureDetector(
                onTap: widget.onRemove,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.black.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.x,
                      size: 10,
                      color: widget.isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Quick Actions Section
// ─────────────────────────────────────────────────────────────

class _QuickActionsSection extends StatelessWidget {
  final bool isDark;
  final List<Map<String, dynamic>> actions;
  final int selectedIndex;
  final ValueChanged<String> onSelectAction;

  const _QuickActionsSection({
    required this.isDark,
    required this.actions,
    required this.selectedIndex,
    required this.onSelectAction,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              LucideIcons.zap,
              size: 13,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Text(
              'QUICK SHORTCUTS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...actions.asMap().entries.map((entry) {
          final idx = entry.key;
          final action = entry.value;
          final isSelected = idx == selectedIndex;

          return SearchResultTile(
            icon: action['icon'] as IconData,
            title: action['label'] as String,
            subtitle: 'Quick navigation shortcut',
            isSelected: isSelected,
            isDark: isDark,
            onTap: () => onSelectAction(action['route'] as String),
          );
        }),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Search Result Group
// ─────────────────────────────────────────────────────────────

class SearchResultGroup extends StatelessWidget {
  final String title;
  final bool isDark;
  final List<Widget> children;

  const SearchResultGroup({
    super.key,
    required this.title,
    required this.isDark,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, top: 10, bottom: 4),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
              letterSpacing: 0.8,
            ),
          ),
        ),
        ...children,
        const SizedBox(height: 4),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Search Result Tile with Matched Text Highlighting
// ─────────────────────────────────────────────────────────────

class SearchResultTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? category;
  final String query;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const SearchResultTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.category,
    this.query = '',
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<SearchResultTile> createState() => _SearchResultTileState();
}

class _SearchResultTileState extends State<SearchResultTile> {
  bool _isHovered = false;

  static const Color _accent = Color(0xFF4F46E5);

  Widget _buildHighlightedText({
    required String text,
    required TextStyle baseStyle,
    required TextStyle highlightStyle,
  }) {
    if (widget.query.isEmpty) {
      return Text(text,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: baseStyle);
    }

    final queryLower = widget.query.toLowerCase().trim();
    final tokens =
        queryLower.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    if (tokens.isEmpty) {
      return Text(text,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: baseStyle);
    }

    // Split text into spans based on query matches
    final spans = <TextSpan>[];
    String remaining = text;

    while (remaining.isNotEmpty) {
      int firstMatchIndex = -1;
      int matchLength = 0;

      for (final token in tokens) {
        final idx = remaining.toLowerCase().indexOf(token);
        if (idx != -1 && (firstMatchIndex == -1 || idx < firstMatchIndex)) {
          firstMatchIndex = idx;
          matchLength = token.length;
        }
      }

      if (firstMatchIndex == -1) {
        spans.add(TextSpan(text: remaining, style: baseStyle));
        break;
      }

      if (firstMatchIndex > 0) {
        spans.add(TextSpan(
          text: remaining.substring(0, firstMatchIndex),
          style: baseStyle,
        ));
      }

      spans.add(TextSpan(
        text: remaining.substring(
            firstMatchIndex, firstMatchIndex + matchLength),
        style: highlightStyle,
      ));

      remaining = remaining.substring(firstMatchIndex + matchLength);
    }

    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(children: spans),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected || _isHovered;

    final titleBaseStyle = TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: 13,
      color: widget.isDark ? Colors.white : const Color(0xFF1E293B),
    );

    final titleHighlightStyle = TextStyle(
      fontWeight: FontWeight.w700,
      fontSize: 13,
      color: widget.isDark ? const Color(0xFF818CF8) : _accent,
    );

    final subBaseStyle = TextStyle(
      fontSize: 11,
      color: widget.isDark ? Colors.white54 : const Color(0xFF64748B),
    );

    final subHighlightStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: widget.isDark ? const Color(0xFF818CF8) : _accent,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? _accent.withValues(alpha: 0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color:
                  active ? _accent.withValues(alpha: 0.35) : Colors.transparent,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: active ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(widget.icon, color: _accent, size: 16),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: _buildHighlightedText(
                            text: widget.title,
                            baseStyle: titleBaseStyle,
                            highlightStyle: titleHighlightStyle,
                          ),
                        ),
                        if (widget.category != null &&
                            widget.category != 'PAGES') ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _accent.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              widget.category!,
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    _buildHighlightedText(
                      text: widget.subtitle,
                      baseStyle: subBaseStyle,
                      highlightStyle: subHighlightStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                LucideIcons.arrowRight,
                size: 14,
                color: active
                    ? _accent
                    : (widget.isDark ? Colors.white24 : Colors.black26),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Search Empty State (With Helpful Guidance and Clear Action)
// ─────────────────────────────────────────────────────────────

class SearchEmptyState extends StatelessWidget {
  final String query;
  final bool isDark;
  final VoidCallback onClear;

  const SearchEmptyState({
    super.key,
    required this.query,
    required this.isDark,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.searchX,
                size: 20,
                color: Color(0xFF4F46E5),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No results found for "$query"',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Try searching by Name, Phone, Project Code, or Status.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: onClear,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF4F46E5),
                backgroundColor:
                    const Color(0xFF4F46E5).withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              icon: const Icon(LucideIcons.x, size: 14),
              label: const Text('Clear Search',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Search Loading Skeleton
// ─────────────────────────────────────────────────────────────

class SearchLoadingSkeleton extends StatefulWidget {
  const SearchLoadingSkeleton({super.key});

  @override
  State<SearchLoadingSkeleton> createState() => _SearchLoadingSkeletonState();
}

class _SearchLoadingSkeletonState extends State<SearchLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, child) {
        final opacity = 0.3 + (_shimmerController.value * 0.4);

        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(4, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: opacity),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 140,
                          height: 12,
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withValues(alpha: opacity),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 200,
                          height: 10,
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withValues(alpha: opacity * 0.6),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
