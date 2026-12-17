import 'package:amathus/utils/constants.dart' as Constants;
import 'package:amathus/views/columnists_view.dart';
import 'package:amathus/views/overview_view.dart';
import 'package:flutter/material.dart';

class MainTabScope extends InheritedWidget {
  final int activeSlot;
  final void Function(int tabIndex) selectTab;

  const MainTabScope({
    super.key,
    required this.activeSlot,
    required this.selectTab,
    required super.child,
  });

  static MainTabScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<MainTabScope>();
  }

  @override
  bool updateShouldNotify(MainTabScope oldWidget) {
    return activeSlot != oldWidget.activeSlot;
  }
}

class MainTabsHost extends StatefulWidget {
  const MainTabsHost({super.key});

  @override
  State<MainTabsHost> createState() => _MainTabsHostState();
}

class _MainTabsHostState extends State<MainTabsHost> {
  int _activeSlot = 0;
  bool _columnistsMounted = false;

  void _selectTab(int tabIndex) {
    if (tabIndex == 0) {
      Constants.newsViewModeNotifier.value = 'top';
      if (_activeSlot != 0) {
        setState(() {
          _activeSlot = 0;
        });
      }
    } else if (tabIndex == 1) {
      Constants.newsViewModeNotifier.value = 'latest';
      if (_activeSlot != 0) {
        setState(() {
          _activeSlot = 0;
        });
      }
    } else if (tabIndex == 2) {
      if (!_columnistsMounted || _activeSlot != 1) {
        setState(() {
          _columnistsMounted = true;
          _activeSlot = 1;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MainTabScope(
      activeSlot: _activeSlot,
      selectTab: _selectTab,
      child: IndexedStack(
        index: _activeSlot,
        children: [
          const OverviewView(),
          if (_columnistsMounted)
            const ColumnistsView()
          else
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}
