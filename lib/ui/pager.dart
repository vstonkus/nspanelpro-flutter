import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'theme.dart';

/// How HA turns the page: every [go] is heard, even for the page it asked
/// for last time. A `ValueNotifier<int>` was not - after a swipe by hand, "page
/// 0" again was no change to it, so the panel stayed where it was.
class PageJump extends ChangeNotifier {
  int _page = 0;
  int get page => _page;

  void go(int page) {
    _page = page;
    notifyListeners();
  }
}

/// Pages side by side, swiped. PageView's horizontal recognizer and the
/// cards' vertical one settle it in the gesture arena, which is the same
/// axis-lock the web cards do by hand.
class PanelPager extends StatefulWidget {
  const PanelPager({
    super.key,
    required this.pages,
    this.jump,
    this.onPage,
    this.showDots = true,
    this.initialPage = 0,
  });
  final List<Widget> pages;

  /// The page dots at the bottom; the swipe card's `dots: false` hides them.
  final bool showDots;
  final int initialPage;

  /// [PageJump.go] and the pager goes there - how HA turns the page.
  final PageJump? jump;
  final ValueChanged<int>? onPage;

  @override
  State<PanelPager> createState() => _PanelPagerState();
}

class _PanelPagerState extends State<PanelPager> {
  late int _index = widget.initialPage.clamp(
    0,
    widget.pages.isEmpty ? 0 : widget.pages.length - 1,
  );
  late final _controller = PageController(initialPage: _index);

  @override
  void initState() {
    super.initState();
    widget.jump?.addListener(_onJump);
    if (_index != 0) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onPage?.call(_index),
      );
    }
  }

  @override
  void dispose() {
    widget.jump?.removeListener(_onJump);
    _controller.dispose();
    super.dispose();
  }

  void _onJump() {
    final i = widget.jump!.page.clamp(0, widget.pages.length - 1);
    if (!_controller.hasClients || i == _index) return;
    _controller.animateToPage(
      i,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final many = widget.pages.length > 1 && widget.showDots;
    return Stack(
      children: [
        PageView.builder(
          controller: _controller,
          // the neighbouring pages are built while this one is shown, not
          // in the middle of the swipe that reveals them
          allowImplicitScrolling: true,
          itemCount: widget.pages.length,
          onPageChanged: (i) {
            setState(() => _index = i);
            widget.onPage?.call(i);
          },
          itemBuilder: (_, i) => PagePadding(
            padding: EdgeInsets.fromLTRB(
              Ns.gap,
              Ns.gap,
              Ns.gap,
              many ? 26 : Ns.gap,
            ),
            child: widget.pages[i],
          ),
        ),
        if (many)
          Positioned(
            left: 0,
            right: 0,
            bottom: 7,
            child: IgnorePointer(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      margin: const EdgeInsets.symmetric(horizontal: 3.5),
                      width: i == _index ? 8 : 7,
                      height: i == _index ? 8 : 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _index
                            ? Ns.text
                            : Colors.white.withValues(alpha: .22),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The page's margin. A finger on the strip above the cards presses what is
/// right under it: the glass ends there, and a finger aimed at the top line
/// often lands on the very edge.
class PagePadding extends SingleChildRenderObjectWidget {
  const PagePadding({super.key, required this.padding, super.child});
  final EdgeInsets padding;

  @override
  RenderPadding createRenderObject(BuildContext context) =>
      _RenderPagePadding(padding: padding);

  @override
  void updateRenderObject(BuildContext context, RenderPadding render) =>
      render.padding = padding;
}

class _RenderPagePadding extends RenderPadding {
  _RenderPagePadding({required super.padding});

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final top = padding.resolve(TextDirection.ltr).top;
    return super.hitTestChildren(
      result,
      position: position.dy < top ? Offset(position.dx, top) : position,
    );
  }
}

/// A page taller than the screen scrolls, as it does in a browser. A vertical
/// drag that starts on a card which takes vertical drags (a vertical light,
/// cover or media card) is still that card's; anywhere else - a sideways card,
/// a button, the gap between cards - it scrolls the page. No scrollbar, and no
/// overscroll effect: the stretch is an animation the GPU would pay for.
class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    // On a page that fits nothing scrolls, and an up or down finger has to
    // lose to somebody: the last recognizer left wins, and that would be a
    // sideways slider.
    onVerticalDragStart: (_) {},
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(
        context,
      ).copyWith(scrollbars: false, overscroll: false),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: child,
      ),
    ),
  );
}
