import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/models/feature_tips.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/hover_menu.dart';
import '../../../widgets/page_dots.dart';
import '../../../widgets/reserved_space.dart';
import 'feature_tip_layer.dart';

/// The library keys this by its ordered, eligible tips. A changed set starts
/// on the same feature if possible, with no stale page offset from storage.
class FeatureTipDeck extends StatefulWidget {
  const FeatureTipDeck({
    super.key,
    required this.strings,
    required this.tips,
    required this.initial,
    required this.actions,
  });

  final AppStrings strings;
  final List<FeatureTip> tips;
  final FeatureTip? initial;
  final ({
    ValueChanged<FeatureTip> select,
    ValueChanged<FeatureTip> open,
    void Function(FeatureTip, bool) hide,
  })
  actions;

  @override
  State<FeatureTipDeck> createState() => _FeatureTipDeckState();
}

class _FeatureTipDeckState extends State<FeatureTipDeck> {
  late final _focus = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  late int _index = widget.tips
      .indexWhere((t) => t == widget.initial)
      .clamp(0, widget.tips.length - 1);

  // Paint earlier tips last so the front card slides over the next card.
  // Reversing both the viewport and indices preserves the swipe direction.
  int _reverse(int index) => widget.tips.length - 1 - index;

  late final _pages = PageController(
    initialPage: _reverse(_index),
    keepPage: false,
  );
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced && !_reduced && _pages.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_reduced || !_pages.hasClients) return;
        final page = _pages.page;
        if (page != null) {
          _pages.jumpToPage(page.round().clamp(0, widget.tips.length - 1));
        }
      });
    }
    _reduced = reduced;
  }

  @override
  void dispose() {
    _focus.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _move(int delta) {
    if (!_pages.hasClients) return;
    final page = _index + delta;
    if (page < 0 || page >= widget.tips.length) return;
    if (_reduced) {
      _pages.jumpToPage(_reverse(page));
    } else {
      _pages.animateToPage(
        _reverse(page),
        duration: AppMotion.sheet,
        curve: AppMotion.travel,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final single = widget.tips.length == 1;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: AppTheme.dockWidth + 2 * AppTheme.dockInset,
          maxHeight: (MediaQuery.sizeOf(context).height * .34).clamp(
            162,
            double.infinity,
          ),
        ),
        child: single
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.dockInset,
                ),
                child: _card(widget.strings, 0),
              )
            : _pager(),
      ),
    );
  }

  Widget _pager() {
    final layers = (widget.tips.length - 1).clamp(0, 2);
    final inset = EdgeInsets.fromLTRB(
      AppTheme.dockInset,
      FeatureTipLayer.step * layers,
      AppTheme.dockInset,
      0,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1),
      },
      child: FocusScope(
        node: _focus,
        child: ReservedSpace(
          sample: Padding(padding: inset, child: _measure()),
          child: Positioned.fill(
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (var depth = layers; depth > 0; depth--)
                  FeatureTipLayer(inset: inset, depth: depth.toDouble()),
                PageView.builder(
                  reverse: true,
                  controller: _pages,
                  pageSnapping: !_reduced,
                  physics: _reduced ? const _ReducedPagePhysics() : null,
                  itemCount: widget.tips.length,
                  onPageChanged: (page) {
                    _index = _reverse(page);
                    widget.actions.select(widget.tips[_index]);
                  },
                  itemBuilder: (_, page) => _page(inset, page),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _measure() => OverflowBox(
    maxHeight: double.infinity,
    fit: OverflowBoxFit.deferToChild,
    child: Stack(
      children: [
        for (final tip in widget.tips)
          _TipContent(tip: tip, strings: widget.strings, multiple: true),
      ],
    ),
  );

  Widget _page(EdgeInsets inset, int page) {
    return AnimatedBuilder(
      animation: _pages,
      child: _card(widget.strings, _reverse(page)),
      builder: (_, child) {
        final position = _pages.page ?? _pages.initialPage.toDouble();
        final behind = (position - page).clamp(0.0, 1.0);
        final active = position.round() == page;
        // The next card is already underneath. Cancel its horizontal travel
        // and bring it forward as the top card clears the stack.
        return FractionalTranslation(
          translation: Offset(-behind, 0),
          child: FeatureTipLayer(
            inset: inset,
            depth: _reduced ? 0 : AppMotion.fade.transform(behind),
            child: ExcludeSemantics(
              excluding: !active,
              child: ExcludeFocus(
                excluding: !active,
                child: IgnorePointer(ignoring: !active, child: child),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _card(AppStrings strings, int index) {
    final tip = widget.tips[index];
    final multiple = widget.tips.length > 1;
    return Material(
      color: context.palette.accentSoft,
      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: HoverTarget(
        child: InkWell(
          onTap: () => widget.actions.open(tip),
          child: LayoutBuilder(
            builder: (_, bounds) => FadingScrollView(
              color: context.palette.accentSoft,
              primary: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: bounds.minHeight),
                child: _TipContent(
                  tip: tip,
                  strings: strings,
                  multiple: multiple,
                  menu: PopupMenuButton<bool>(
                    padding: EdgeInsets.all(isDesktop ? 6 : 8),
                    iconSize: AppTheme.toolbarIconSize,
                    popUpAnimationStyle: AppTheme.overlayMotion(context),
                    tooltip: strings.hintMenu,
                    icon: const MotionIcon(AppIcons.ellipsis),
                    onSelected: (permanent) =>
                        widget.actions.hide(tip, permanent),
                    itemBuilder: (_) => [
                      HoverMenu<bool>(
                        items: [
                          PopupMenuItem(
                            value: false,
                            child: Text(strings.hintLater),
                          ),
                          PopupMenuItem(
                            value: true,
                            child: Text(strings.hintNever),
                          ),
                        ],
                      ),
                    ],
                  ),
                  pager: multiple
                      ? _Controls(
                          index,
                          widget.tips.length,
                          _move,
                          strings,
                          _pages,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TipContent extends StatelessWidget {
  const _TipContent({
    required this.tip,
    required this.strings,
    required this.multiple,
    this.menu,
    this.pager,
  });

  final FeatureTip tip;
  final AppStrings strings;
  final bool multiple;
  final Widget? menu;
  final Widget? pager;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    final (icon, body) = switch (tip) {
      FeatureTip.pill => (AppIcons.mic, strings.hintPill),
      FeatureTip.keyboard => (AppIcons.keyboard, strings.hintKeyboard),
      FeatureTip.summary => (AppIcons.sparkles, strings.hintSummary),
      FeatureTip.dictionary => (AppIcons.bookOpen, strings.hintDictionary),
      FeatureTip.cleanup => (AppIcons.spellCheck, strings.hintCleanup),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(isDesktop ? 12 : 16, 4, 4, 5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: 8,
                children: [
                  MotionIcon(
                    icon,
                    color: p.accentDeep,
                    size: isDesktop ? 18 : 21,
                  ),
                  Expanded(
                    child: Text(
                      strings.featureTipTitle(tip),
                      style: type.titleMedium,
                    ),
                  ),
                  menu ?? SizedBox.square(dimension: AppTheme.controlExtent),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(body, style: type.bodyMedium),
              ),
            ],
          ),
          _footer(context),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    final color = context.palette.accentDeep;
    final action = switch (tip) {
      FeatureTip.dictionary => strings.dictionaryAction,
      FeatureTip.cleanup => strings.cleanupAction,
      _ => strings.hintSetup,
    };
    final link = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            action,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: color),
          ),
        ),
        MotionIcon(AppIcons.chevronRight, color: color, size: 19),
      ],
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: AppTheme.controlExtent),
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.end,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: isDesktop ? 5 : 10),
            child: link,
          ),
          if (multiple)
            pager ??
                SizedBox(
                  width: _Controls.width,
                  height: AppTheme.controlExtent,
                ),
        ],
      ),
    );
  }
}

/// Keep direct dragging and page selection, then settle in a single frame.
class _ReducedPagePhysics extends PageScrollPhysics {
  const _ReducedPagePhysics({super.parent});

  @override
  _ReducedPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _ReducedPagePhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (!position.hasViewportDimension || !position.hasContentDimensions) {
      return null;
    }
    final extent = position.viewportDimension;
    if (extent <= 0) return null;
    final page = position.pixels / extent;
    final bias = velocity.abs() > toleranceFor(position).velocity
        ? velocity.sign * .5
        : 0.0;
    final target = ((page + bias).roundToDouble() * extent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    return target == position.pixels ? null : _PageSnap(target.toDouble());
  }
}

class _PageSnap extends Simulation {
  _PageSnap(this.target);

  final double target;

  @override
  double x(double time) => target;

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => true;
}

class _Controls extends StatelessWidget {
  const _Controls(this.index, this.count, this.move, this.strings, this.pages);

  final AppStrings strings;
  final PageController pages;

  static double get width => 2 * AppTheme.controlExtent + 46;
  final int index;
  final int count;
  final ValueChanged<int> move;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return SizedBox(
      width: width,
      child: Row(
        children: [
          IconButton(
            tooltip: strings.hintPrevious,
            onPressed: index > 0 ? () => move(-1) : null,
            color: p.accentDeep,
            icon: const MotionIcon(AppIcons.chevronLeft, size: 21),
          ),
          Expanded(
            child: Semantics(
              liveRegion: true,
              label: strings.hintProgress(index + 1, count),
              child: PageDots.tips(index: index, count: count, pages: pages),
            ),
          ),
          IconButton(
            tooltip: strings.hintNext,
            onPressed: index + 1 < count ? () => move(1) : null,
            color: p.accentDeep,
            icon: const MotionIcon(AppIcons.chevronRight, size: 21),
          ),
        ],
      ),
    );
  }
}
