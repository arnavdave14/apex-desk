import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import '../dashboard_shell.dart' show heroSearchFocusTriggerProvider;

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

  // ── Search Engine State ──
  Timer? _debounce;
  List<Map<String, dynamic>> _sqLiteResults = [];
  List<String> _recentSearchesLive = [];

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
  static const Duration _panelDuration = Duration(milliseconds: 750);
  static const Duration _pillDuration = Duration(milliseconds: 500);

  // Recent searches — hydrated from sqflite via SearchHistoryRepository
  List<String> get _recentSearches => _recentSearchesLive.isNotEmpty
      ? _recentSearchesLive
      : ['Dashboard', 'Employees', 'Attendance', 'Projects'];

  final List<Map<String, dynamic>> _quickActions = [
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
      'label': 'Generate Report',
      'icon': LucideIcons.fileSpreadsheet,
      'route': '/admin/settings',
    },
  ];

  @override
  void initState() {
    super.initState();
    widget.searchFocusNode.addListener(_onFocusChange);
    _loadRecentSearches();

    // ── Panel Animation Controller (750ms duration) ──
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
      begin: const Offset(0, -0.08),
      end: Offset.zero,
    ).animate(panelCurve);

    _panelScaleAnim = Tween<double>(begin: 0.94, end: 1.0).animate(panelCurve);

    _panelFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(panelCurve);

    // ── Suffix Icon Controller (500ms duration) ──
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
      setState(() {
        if (!_hasFocus) _selectedIndex = -1;
      });
      _syncAnimations();
    }
  }

  @override
  void didUpdateWidget(QuickSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchQuery != widget.searchQuery) {
      setState(() {
        _selectedIndex = -1;
        if (widget.searchQuery.length == 1) {
          _simulateLoading();
        }
      });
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

  void _simulateLoading() {
    setState(() => _isLoading = true);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _isLoading = false);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.searchFocusNode.removeListener(_onFocusChange);
    _suffixAnimController.dispose();
    _panelController.dispose();
    super.dispose();
  }

  // ── Load recent searches from sqflite ──
  Future<void> _loadRecentSearches() async {
    // Recent searches to be loaded from SharedPreferences or Backend
    if (mounted) {
      setState(() {
        _recentSearchesLive = ['Dashboard', 'Employees', 'Attendance', 'Projects'];
      });
    }
  }

  // ── Save search to history ──
  Future<void> _saveSearchHistory(String query) async {
    if (query.trim().length < 2) return;
    // History saving to be re-implemented with SharedPreferences or Backend
  }

  // ── Fuzzy match score (higher = better match) ──
  // 0 = no match, >0 = match
  int _fuzzyScore(String text, String query) {
    final t = text.toLowerCase();
    final q = query.toLowerCase();
    if (t == q) return 100;
    if (t.startsWith(q)) return 80;
    if (t.contains(q)) return 60;
    // Levenshtein distance ≤ 2 (typo tolerance)
    if (q.length >= 3 && _levenshtein(t, q) <= 2) return 30;
    return 0;
  }

  int _levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;
    final d = List.generate(
      s.length + 1,
      (i) => List.generate(t.length + 1, (j) => j == 0 ? i : (i == 0 ? j : 0)),
    );
    for (int i = 1; i <= s.length; i++) {
      for (int j = 1; j <= t.length; j++) {
        final cost = s[i - 1] == t[j - 1] ? 0 : 1;
        d[i][j] = [
          d[i - 1][j] + 1,
          d[i][j - 1] + 1,
          d[i - 1][j - 1] + cost,
        ].reduce((a, b) => a < b ? a : b);
      }
    }
    return d[s.length][t.length];
  }

  // ── Debounced SQLite search ──
  void _onSearchChanged(String q) {
    _debounce?.cancel();
    final trimmed = q.trim();

    // 2-character minimum — clear results immediately below threshold
    if (trimmed.length < 2) {
      if (mounted) setState(() => _sqLiteResults = []);
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () {
      _fetchSQLiteResults(trimmed);
    });
  }

  Future<void> _fetchSQLiteResults(String q) async {
    if (!mounted) return;
    final results = <Map<String, dynamic>>[];

    try {
      // 1. Employees from dummy array (No SQLite anymore)
      // Fallback: Dummy/Sample Employees list to ensure search always works even if DB users table is unpopulated
      final dummyEmployees = [
        {
          'name': 'Aman Sharma',
          'email': 'aman@office.com',
          'position': 'Senior Developer',
          'department': 'Engineering',
        },
        {
          'name': 'Priya Singh',
          'email': 'priya@office.com',
          'position': 'UI/UX Designer',
          'department': 'Design',
        },
        {
          'name': 'Rohit Verma',
          'email': 'rohit@office.com',
          'position': 'Sales Manager',
          'department': 'Sales',
        },
        {
          'name': 'Neha Gupta',
          'email': 'neha@office.com',
          'position': 'HR Manager',
          'department': 'HR',
        },
        {
          'name': 'Vikram Patel',
          'email': 'vikram@office.com',
          'position': 'QA Engineer',
          'department': 'Engineering',
        },
        {
          'name': 'Anjali Mehta',
          'email': 'anjali@office.com',
          'position': 'Product Manager',
          'department': 'Product',
        },
        {
          'name': 'Rahul Sharma',
          'email': 'rahul@office.com',
          'position': 'Backend Developer',
          'department': 'Engineering',
        },
      ];

      for (final emp in dummyEmployees) {
        final name = emp['name']!;
        final pos = emp['position']!;
        final email = emp['email']!;
        // Check if not already added from DB
        final alreadyAdded = results.any(
          (r) => (r['title'] as String).toLowerCase() == name.toLowerCase(),
        );
        if (!alreadyAdded) {
          final score = _fuzzyScore(name, q) > 0
              ? _fuzzyScore(name, q)
              : (_fuzzyScore(pos, q) > 0
                    ? _fuzzyScore(pos, q)
                    : _fuzzyScore(email, q));
          if (score > 0) {
            results.add({
              'title': name,
              'subtitle': 'Employee • $pos',
              'icon': LucideIcons.user,
              'route': '/admin/employees',
              'category': 'EMPLOYEES',
              'score': score,
            });
          }
        }
      }

      // 2. Projects (Mocked/Disabled temporarily)
      // 3. Leads (Mocked/Disabled temporarily)
    } catch (_) {}

    // Sort by fuzzy score descending
    results.sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));

    if (mounted) setState(() => _sqLiteResults = results);
  }

  bool get _hasFocus => widget.searchFocusNode.hasFocus;
  bool get _isOpen => _hasFocus || widget.searchQuery.isNotEmpty;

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

  List<Map<String, dynamic>> _getFlattenedSelectableItems() {
    if (widget.searchQuery.isEmpty) {
      return _quickActions
          .map((a) => {'title': a['label'], 'route': a['route']})
          .toList();
    } else {
      final q = widget.searchQuery.toLowerCase();
      // Combine static page matches + SQLite results
      final staticMatches = widget.searchItems.where((item) {
        final title = (item['title'] as String).toLowerCase();
        final sub = (item['subtitle'] as String).toLowerCase();
        return _fuzzyScore(title, q) > 0 || _fuzzyScore(sub, q) > 0;
      }).toList();
      return [...staticMatches, ..._sqLiteResults];
    }
  }

  void _onSelectRoute(String route) {
    _closeSearch();
    context.go(route);
  }

  void _closeSearch() {
    widget.searchFocusNode.unfocus();
    if (widget.searchQuery.isNotEmpty) {
      widget.onClear();
    }
    if (mounted) {
      setState(() {
        _selectedIndex = -1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Listen to global Ctrl+K focus trigger
    ref.listen<int>(heroSearchFocusTriggerProvider, (prev, next) {
      if (next > 0) {
        widget.searchFocusNode.requestFocus();
      }
    });

    return Focus(
      onKeyEvent: _handleKeyEvent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Search Pill ──
          _buildSearchPill(context, isDark),

          // ── Inline Animated Command Palette Recommendation Panel ──
          // Top-to-bottom opening & bottom-to-top closing with explicit 750ms animation controller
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
              isLoading: _isLoading,
              searchQuery: widget.searchQuery,
              searchItems: widget.searchItems,
              recentSearches: _recentSearches,
              quickActions: _quickActions,
              sqLiteResults: _sqLiteResults,
              selectedIndex: _selectedIndex,
              onSelectRoute: (route) {
                _saveSearchHistory(widget.searchController.text);
                _onSelectRoute(route);
              },
              onSelectRecent: (term) {
                widget.searchController.text = term;
                widget.onChanged(term);
                _onSearchChanged(term);
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _wasFocusedOnPointerDown = false;

  Widget _buildSearchPill(BuildContext context, bool isDark) {
    return Listener(
      onPointerDown: (_) {
        _wasFocusedOnPointerDown = _hasFocus;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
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
                        alpha: _hasFocus ? 0.75 : (_isHovered ? 0.68 : 0.60),
                      )
                    : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _hasFocus
                      ? (isDark
                            ? Colors.white.withValues(alpha: 0.65)
                            : _accent)
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.22)
                            : Colors.grey.withValues(alpha: 0.25)),
                  width: _hasFocus ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: _hasFocus ? 0.16 : (_isHovered ? 0.12 : 0.08),
                    ),
                    blurRadius: _hasFocus ? 20 : (_isHovered ? 14 : 8),
                    spreadRadius: _hasFocus ? 0 : -1,
                    offset: const Offset(0, 4),
                  ),
                  if (_hasFocus)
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
                      onTap: () {
                        if (_isOpen) {
                          _closeSearch();
                        } else {
                          widget.searchFocusNode.requestFocus();
                        }
                      },
                      child: Icon(
                        LucideIcons.search,
                        size: 18,
                        color: _hasFocus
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
                          widget.onChanged(val);
                          _onSearchChanged(val);
                        },
                        scrollPadding: EdgeInsets.zero,
                        onTap: () {
                          if (_wasFocusedOnPointerDown) {
                            _closeSearch();
                          }
                        },
                        style: TextStyle(
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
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
    );
  }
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
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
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
  final bool isLoading;
  final String searchQuery;
  final List<Map<String, dynamic>> searchItems;
  final List<String> recentSearches;
  final List<Map<String, dynamic>> quickActions;
  final List<Map<String, dynamic>> sqLiteResults;
  final int selectedIndex;
  final ValueChanged<String> onSelectRoute;
  final ValueChanged<String> onSelectRecent;

  const SearchRecommendationPanel({
    super.key,
    required this.width,
    required this.isDark,
    required this.isLoading,
    required this.searchQuery,
    required this.searchItems,
    required this.recentSearches,
    required this.quickActions,
    required this.sqLiteResults,
    required this.selectedIndex,
    required this.onSelectRoute,
    required this.onSelectRecent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      constraints: const BoxConstraints(maxHeight: 380),
      decoration: BoxDecoration(
        // Theme-aware translucent glass effect: white 85% in light mode, navy 75% in dark mode
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.75)
            : Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.15)
              : Colors.black.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.10),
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
          // Recent Searches Section
          RecentSearchSection(
            isDark: isDark,
            recentItems: recentSearches,
            onSelect: onSelectRecent,
          ),

          const SizedBox(height: 16),
          Divider(
            height: 1,
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFF1F5F9),
          ),
          const SizedBox(height: 16),

          // Quick Actions Section
          QuickActionsSection(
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

    // Combine static page results + SQLite dynamic results
    final Map<String, List<Map<String, dynamic>>> grouped = {};

    // Static navigation pages (fuzzy matched)
    for (final item in searchItems) {
      final title = (item['title'] as String).toLowerCase();
      final sub = item.containsKey('subtitle')
          ? (item['subtitle'] as String).toLowerCase()
          : '';
      final score = _fuzzyScoreStatic(title, sub, query);
      if (score > 0) {
        grouped.putIfAbsent('PAGES', () => []).add(item);
      }
    }

    // SQLite dynamic results (already grouped by category)
    for (final item in sqLiteResults) {
      final cat = item['category'] as String? ?? 'RESULTS';
      grouped.putIfAbsent(cat, () => []).add(item);
    }

    if (grouped.isEmpty) {
      return SearchEmptyState(query: searchQuery, isDark: isDark);
    }

    // Preferred category order
    const order = ['EMPLOYEES', 'PROJECTS', 'LEADS', 'PAGES', 'RESULTS'];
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
        final items = entry.value;

        return SearchResultGroup(
          title: groupTitle,
          isDark: isDark,
          children: items.map((item) {
            final itemIndex = currentIndexTracker++;
            final isSelected = itemIndex == selectedIndex;

            return SearchResultTile(
              icon: item['icon'] as IconData,
              title: item['title'] as String,
              subtitle: item.containsKey('subtitle')
                  ? item['subtitle'] as String
                  : '',
              isSelected: isSelected,
              isDark: isDark,
              onTap: () => onSelectRoute(item['route'] as String),
            );
          }).toList(),
        );
      }).toList(),
    );
  }

  // Static fuzzy scorer for SearchRecommendationPanel (stateless context)
  static int _fuzzyScoreStatic(String title, String sub, String query) {
    if (title == query) return 100;
    if (title.startsWith(query)) return 80;
    if (title.contains(query)) return 60;
    if (sub.contains(query)) return 40;
    return 0;
  }
}

// ─────────────────────────────────────────────────────────────
// Recent Search Section
// ─────────────────────────────────────────────────────────────

class RecentSearchSection extends StatelessWidget {
  final bool isDark;
  final List<String> recentItems;
  final ValueChanged<String> onSelect;

  const RecentSearchSection({
    super.key,
    required this.isDark,
    required this.recentItems,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: recentItems.map((term) {
            return _RecentChip(
              label: term,
              isDark: isDark,
              onTap: () => onSelect(term),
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

  const _RecentChip({
    required this.label,
    required this.isDark,
    required this.onTap,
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
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                size: 12,
                color: _isHovered
                    ? const Color(0xFF4F46E5)
                    : (widget.isDark
                          ? Colors.white60
                          : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 6),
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

class QuickActionsSection extends StatelessWidget {
  final bool isDark;
  final List<Map<String, dynamic>> actions;
  final int selectedIndex;
  final ValueChanged<String> onSelectAction;

  const QuickActionsSection({
    super.key,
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
              'QUICK ACTIONS',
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
            subtitle: 'Quick Navigation',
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
          padding: const EdgeInsets.only(left: 8, top: 8, bottom: 4),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
              letterSpacing: 0.8,
            ),
          ),
        ),
        ...children,
        const SizedBox(height: 6),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Search Result Tile
// ─────────────────────────────────────────────────────────────

class SearchResultTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const SearchResultTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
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

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected || _isHovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? _accent.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border(
              left: BorderSide(
                color: active ? _accent : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: active ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(widget.icon, color: _accent, size: 15),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: widget.isDark
                            ? Colors.white54
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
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
// Search Empty State
// ─────────────────────────────────────────────────────────────

class SearchEmptyState extends StatelessWidget {
  final String query;
  final bool isDark;

  const SearchEmptyState({
    super.key,
    required this.query,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.searchX,
                size: 22,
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
              'Try searching for another keyword or page.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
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
