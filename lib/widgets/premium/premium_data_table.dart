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

  const PremiumDataTable({
    super.key,
    required this.isDark,
    required this.columns,
    required this.rows,
    this.columnFlexes,
    this.minWidth = 600.0,
    this.fixedLeftColumns = 1,
  });

  @override
  State<PremiumDataTable> createState() => _PremiumDataTableState();
}

class _PremiumDataTableState extends State<PremiumDataTable> {
  final ScrollController _verticalController = ScrollController();
  final ScrollController _horizontalController = ScrollController();

  @override
  void dispose() {
    _verticalController.dispose();
    _horizontalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
              horizontalMargin: 24,
              columnSpacing: 24,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // If available width is less than minWidth, disable fixed columns
              // to prevent the assertion error in DataTable2
              final int effectiveFixedCols =
                  constraints.maxWidth < widget.minWidth
                      ? 0
                      : widget.fixedLeftColumns;
              return DataTable2(
                showCheckboxColumn: false,
                columns: widget.columns,
                rows: widget.rows,
                minWidth: widget.minWidth,
                fixedLeftColumns: effectiveFixedCols,
                scrollController: _verticalController,
              );
            },
          ),
        ),
      ),
    );
  }
}
