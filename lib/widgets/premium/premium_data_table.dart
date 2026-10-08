import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:data_table_2/data_table_2.dart';

class PremiumDataTable extends StatefulWidget {
  final bool isDark;
  final List<DataColumn> columns;
  final List<DataRow> rows;
  final List<int>? columnFlexes;
  final double minWidth;
  final int fixedLeftColumns;
  final double horizontalMargin;
  final double columnSpacing;
  final ScrollController? horizontalScrollController;

  const PremiumDataTable({
    super.key,
    required this.isDark,
    required this.columns,
    required this.rows,
    this.columnFlexes,
    this.minWidth = 600.0,
    this.fixedLeftColumns = 1,
    this.horizontalMargin = 24.0,
    this.columnSpacing = 24.0,
    this.horizontalScrollController,
  });

  @override
  State<PremiumDataTable> createState() => _PremiumDataTableState();
}

class _PremiumDataTableState extends State<PremiumDataTable> {
  final ScrollController _verticalController = ScrollController();
  late final ScrollController _horizontalController =
      widget.horizontalScrollController ?? ScrollController();

  @override
  void dispose() {
    _verticalController.dispose();
    if (widget.horizontalScrollController == null) {
      _horizontalController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    double totalFixed = 0;
    for (final col in widget.columns) {
      if (col is DataColumn2 && col.fixedWidth != null) {
        totalFixed += col.fixedWidth!;
      }
    }
    final spacingNeeded = (widget.horizontalMargin * 2) +
        (widget.columnSpacing * (widget.columns.isNotEmpty ? widget.columns.length - 1 : 0));
    final calculatedMin = totalFixed + spacingNeeded + 32.0;
    final effectiveMinWidth = widget.minWidth > calculatedMin ? widget.minWidth : calculatedMin;

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
        child: Theme(
          data: Theme.of(context).copyWith(
            dividerColor: widget.isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.05),
            dataTableTheme: DataTableThemeData(
              headingRowColor: WidgetStateProperty.all(
                widget.isDark
                    ? const Color(0xFF1E293B)
                    : Colors.white,
              ),
              dataRowColor: WidgetStateProperty.resolveWith<Color>((
                states,
              ) {
                if (states.contains(WidgetState.hovered)) {
                  return widget.isDark
                      ? const Color(0xFF28364B)
                      : const Color(0xFFF1F5F9);
                }
                return widget.isDark
                    ? const Color(0xFF1E293B)
                    : Colors.white;
              }),
              headingTextStyle: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: widget.isDark ? Colors.white60 : Colors.black54,
                letterSpacing: 0.3,
              ),
              dataTextStyle: TextStyle(
                fontSize: 14,
                color: widget.isDark ? Colors.white : Colors.black87,
              ),
              horizontalMargin: widget.horizontalMargin,
              columnSpacing: widget.columnSpacing,
            ),
          ),
          child: DataTable2(
            showCheckboxColumn: false,
            columns: widget.columns,
            rows: widget.rows,
            minWidth: effectiveMinWidth,
            fixedLeftColumns: widget.fixedLeftColumns,
            fixedColumnsColor:
                widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            fixedCornerColor:
                widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            horizontalMargin: widget.horizontalMargin,
            columnSpacing: widget.columnSpacing,
            scrollController: _verticalController,
            horizontalScrollController: _horizontalController,
          ),
        ),
      ),
    );
  }
}
