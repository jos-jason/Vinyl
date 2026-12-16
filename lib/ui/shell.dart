import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ceramic.dart';
import 'library/library_screen.dart';
import 'player/mini_player.dart';
import 'search/search_screen.dart';
import 'settings/settings_screen.dart';
import 'theme.dart';

/// The three tabs, with the mini player floating above the tab bar.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  /// Each tab keeps its own stack of pages, so the mini player and tab bar
  /// stay put while you move through the library.
  final _navigators = List.generate(3, (_) => GlobalKey<NavigatorState>());

  static const _tabs = [
    (label: 'Library', icon: Icons.library_music_outlined, selected: Icons.library_music),
    (label: 'Search', icon: Icons.search, selected: Icons.search),
    (label: 'Settings', icon: Icons.settings_outlined, selected: Icons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    const roots = [LibraryScreen(), SearchScreen(), SettingsScreen()];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _navigators[_tab].currentState?.maybePop() ?? false) return;
        if (_tab != 0) {
          setState(() => _tab = 0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            for (var i = 0; i < roots.length; i++)
              Navigator(
                key: _navigators[i],
                onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => roots[i]),
              ),
          ],
        ),
        bottomNavigationBar: _BarEdge(
          rich: c.rich,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.glass,
              border: c.rich ? null : Border(top: BorderSide(color: c.glassBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const MiniPlayer(),
                  Row(
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        Expanded(
                          child: InkResponse(
                            onTap: () => setState(() => _tab = i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: c.rich && _tab == i
                                          ? c.accent.withValues(alpha: 0.16)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      _tab == i ? _tabs[i].selected : _tabs[i].icon,
                                      color: _tab == i ? c.accent : c.secondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _tabs[i].label,
                                    style: TextStyle(fontSize: 11, color: _tab == i ? c.accent : c.secondary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// In the ceramic look the tab bar's edge is a charcoal sketch line.
class _BarEdge extends StatelessWidget {
  const _BarEdge({required this.rich, required this.child});
  final bool rich;
  final Widget child;

  @override
  Widget build(BuildContext context) => rich ? SketchLine(atTop: true, child: child) : child;
}
