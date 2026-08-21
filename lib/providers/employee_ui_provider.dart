// A provider to hold the user's chosen sidebar layout density
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum LayoutDensity { comfortable, compact, spacious }

enum EmsAnimStyle { smooth, snappy, none }

class EmployeeUiPrefs {
  final LayoutDensity density;
  final EmsAnimStyle animStyle;
  final bool showSidebarLabels;
  final bool collapsedSidebar;

  const EmployeeUiPrefs({
    this.density = LayoutDensity.comfortable,
    this.animStyle = EmsAnimStyle.smooth,
    this.showSidebarLabels = true,
    this.collapsedSidebar = false,
  });

  EmployeeUiPrefs copyWith({
    LayoutDensity? density,
    EmsAnimStyle? animStyle,
    bool? showSidebarLabels,
    bool? collapsedSidebar,
  }) {
    return EmployeeUiPrefs(
      density: density ?? this.density,
      animStyle: animStyle ?? this.animStyle,
      showSidebarLabels: showSidebarLabels ?? this.showSidebarLabels,
      collapsedSidebar: collapsedSidebar ?? this.collapsedSidebar,
    );
  }
}

class EmployeeUiNotifier extends Notifier<EmployeeUiPrefs> {
  @override
  EmployeeUiPrefs build() => const EmployeeUiPrefs();

  void setDensity(LayoutDensity d) => state = state.copyWith(density: d);
  void setAnimStyle(EmsAnimStyle a) => state = state.copyWith(animStyle: a);
  void toggleSidebarLabels() =>
      state = state.copyWith(showSidebarLabels: !state.showSidebarLabels);
  void toggleCollapsedSidebar() =>
      state = state.copyWith(collapsedSidebar: !state.collapsedSidebar);
}

final employeeUiProvider =
    NotifierProvider<EmployeeUiNotifier, EmployeeUiPrefs>(
      EmployeeUiNotifier.new,
    );
