import 'dart:async';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'state/table_controller.dart';
import 'services/table_support_service.dart';
import 'ui/table_presentation.dart';
import 'ui/game_system_ui.dart';
import 'ui/table_theme.dart';
import 'ui/table_recovery_details.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TriplingTableApp());
}

class TriplingTableApp extends StatefulWidget {
  const TriplingTableApp({super.key, this.controller});

  final TableController? controller;
  @override
  State<TriplingTableApp> createState() => _TriplingTableAppState();
}

class _TriplingTableAppState extends State<TriplingTableApp>
    with WidgetsBindingObserver {
  late final controller = widget.controller ?? TableController();
  bool ready = false;
  String? _lastTheme;
  void _themeChanged() {
    final theme = controller.state.settings['theme']?.toString();
    if (theme == _lastTheme) return;
    _lastTheme = theme;
    if (mounted) setState(() {});
  }

  TableStartupIssue? startupIssue;
  DateTime? startupObservedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller.addListener(_themeChanged);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      startupIssue = null;
      startupObservedAt = null;
    });
    try {
      await controller.initialize();
      if (!controller.ready) {
        _showStartupIssue(
          controller.startupIssue ??
              const TableStartupIssue('Unable to read table storage'),
        );
        return;
      }
      if (!mounted) return;
      setState(() {
        ready = true;
      });
      unawaited(WakelockPlus.enable().catchError((Object _) {}));
      unawaited(TableSupportService.instance.initialize());
    } catch (e) {
      _showStartupIssue(TableStartupIssue.fromFailure(e));
    }
  }

  void _showStartupIssue(TableStartupIssue issue) {
    if (!mounted) return;
    setState(() {
      startupIssue = issue;
      startupObservedAt = DateTime.now();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      controller.settleHistoryGroup();
      unawaited(controller.flush());
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(WakelockPlus.enable().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(_themeChanged);
    if (widget.controller == null) controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tripling Table',
    // Tooltips are never part of table interaction, including overlay routes.
    // Controls supply their own names, values and actions to accessibility.
    builder: (context, child) => TooltipVisibility(
      visible: false,
      child: child ?? const SizedBox.shrink(),
    ),
    debugShowCheckedModeBanner: false,
    theme: tableTheme(Brightness.light),
    darkTheme: tableTheme(Brightness.dark),
    themeMode: !ready
        ? ThemeMode.dark
        : switch (controller.state.settings['theme']) {
            'light' => ThemeMode.light,
            'system' => ThemeMode.system,
            _ => ThemeMode.dark,
          },
    home: ready
        ? GameSystemUi(child: TablePresentation(controller: controller))
        : Scaffold(
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, viewport) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: viewport.maxHeight),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.spa_outlined, size: 56),
                              const SizedBox(height: 20),
                              const Text(
                                'Tripling Table',
                                style: TextStyle(fontSize: 32),
                              ),
                              const SizedBox(height: 12),
                              if (startupIssue case final issue?) ...[
                                Text(
                                  'Couldn’t open this table',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                if (issue.originalKept)
                                  const Text('Your original save was kept.'),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _load,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Try again'),
                                ),
                                TextButton(
                                  onPressed: () => showTableRecoveryDetails(
                                    context,
                                    category: issue.category,
                                    observedAt: startupObservedAt!,
                                  ),
                                  child: const Text('Technical details'),
                                ),
                              ] else ...[
                                const Text('Opening your table…'),
                                const SizedBox(height: 24),
                                const CircularProgressIndicator(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
  );
}
