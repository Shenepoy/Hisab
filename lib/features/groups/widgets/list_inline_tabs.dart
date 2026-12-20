import 'package:custom_sliding_segmented_control/custom_sliding_segmented_control.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/ui_perf.dart';

/// The rounded sliding group tabs from 0.8.4, driven by the active list route.
class ListInlineTabs extends StatefulWidget {
  const ListInlineTabs({
    super.key,
    required this.index,
    required this.onChanged,
    this.pageController,
  });
  final int index;
  final ValueChanged<int> onChanged;
  final PageController? pageController;

  @override
  State<ListInlineTabs> createState() => _ListInlineTabsState();
}

class _ListInlineTabsState extends State<ListInlineTabs> {
  late final int _initialIndex;
  late final CustomSegmentedController<int> _controller;

  @override
  void initState() {
    super.initState();
    _initialIndex = widget.index;
    _controller = CustomSegmentedController<int>(value: widget.index);
  }

  @override
  void didUpdateWidget(covariant ListInlineTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.value != widget.index) {
      // The package dispatches onValueChanged when its controller changes.
      // Apply external swipe/route changes after build, without navigating again.
      final index = widget.index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.index == index) _controller.value = index;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pager = widget.pageController;
    if (pager != null) {
      return _PagerTabStrip(
        controller: pager,
        index: widget.index,
        onChanged: widget.onChanged,
      );
    }
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Theme(
      data: theme.copyWith(
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CustomSlidingSegmentedControl<int>(
          controller: _controller,
          initialValue: _initialIndex,
          children: {
            for (final (index, label) in [
              'expenses',
              'balance',
              'people',
            ].indexed)
              index: Padding(
                key: ValueKey('list_tab_$label'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Semantics(
                  selected: widget.index == index,
                  child: Text(
                    label.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: widget.index == index
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          },
          height: 52,
          padding: 16,
          innerPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
          ),
          thumbDecoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(10),
            boxShadow: UiPerf.preferCheapShadows
                ? null
                : [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.1),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          isStretch: true,
          duration: UiPerf.preferInstantShellTabs || reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          onValueChanged: (value) {
            if (value != widget.index) widget.onChanged(value);
          },
        ),
      ),
    );
  }
}

/// The thumb is positioned by the viewport, including during a reversed drag.
class _PagerTabStrip extends StatelessWidget {
  const _PagerTabStrip({
    required this.controller,
    required this.index,
    required this.onChanged,
  });

  final PageController controller;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const labels = ['expenses', 'balance', 'people'];
    return SizedBox(
      height: 52,
      child: Material(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabWidth = constraints.maxWidth / labels.length;
              return AnimatedBuilder(
                animation: controller,
                child: Row(
                  children: [
                    for (final (tab, label) in labels.indexed)
                      Expanded(
                        child: Semantics(
                          selected: index == tab,
                          child: InkWell(
                            key: ValueKey('list_tab_$label'),
                            onTap: () => onChanged(tab),
                            borderRadius: BorderRadius.circular(10),
                            child: Center(
                              child: Text(
                                label.tr(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: index == tab
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                builder: (context, tabs) {
                  final page = controller.positions.length == 1
                      ? controller.page ?? index.toDouble()
                      : index.toDouble();
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      PositionedDirectional(
                        start: tabWidth * page.clamp(0, labels.length - 1),
                        width: tabWidth,
                        top: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          key: const ValueKey('list_tab_thumb'),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      tabs!,
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
