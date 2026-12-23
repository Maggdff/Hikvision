import 'dart:async';

import 'package:flutter/material.dart';

import '../core/colors.dart';
import 'widgets.dart';

class HomeBannerSlide {
  const HomeBannerSlide({
    required this.title,
    required this.image,
    required this.background,
    required this.onTap,
    this.subtitle,
    this.imageUrl,
  });

  final String title, image;
  final String? subtitle, imageUrl;
  final Color background;
  final VoidCallback onTap;
}

class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({super.key, required this.slides})
      : assert(slides.length > 0);

  final List<HomeBannerSlide> slides;

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel>
    with WidgetsBindingObserver {
  late final _controller = PageController(
    initialPage: 100 * widget.slides.length,
    keepPage: false,
  );
  Timer? _timer;
  int _selected = 0;
  bool _paused = false;
  bool _visible = false;
  bool _holding = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        TickerMode.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _schedule(state);

  void _schedule([AppLifecycleState? state]) {
    _timer?.cancel();
    _timer = null;
    final lifecycle = state ?? WidgetsBinding.instance.lifecycleState;
    if (!_visible ||
        _paused ||
        _holding ||
        _reduceMotion ||
        widget.slides.length < 2 ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_controller.hasClients ||
          _controller.position.isScrollingNotifier.value) {
        return;
      }
      final page = _controller.page?.round() ?? _controller.initialPage;
      _animateTo(page + 1);
    });
  }

  void _animateTo(int page) {
    if (!_controller.hasClients) return;
    if (_reduceMotion) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _goTo(int index) {
    final page = _controller.page?.round() ?? _controller.initialPage;
    _animateTo(page - page % widget.slides.length + index);
    _schedule();
  }

  void _hold(bool held) {
    _holding = held;
    _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canPlay = !_reduceMotion && widget.slides.length > 1;
    return Column(
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final height = (constraints.maxWidth / 3.15).clamp(112.0, 158.0);
          return SizedBox(
            height: height,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Listener(
                onPointerDown: (_) => _hold(true),
                onPointerUp: (_) => _hold(false),
                onPointerCancel: (_) => _hold(false),
                child: PageView.builder(
                  controller: _controller,
                  allowImplicitScrolling: true,
                  onPageChanged: (page) => setState(() {
                    _selected = page % widget.slides.length;
                  }),
                  itemBuilder: (_, page) => _BannerCard(
                      slide: widget.slides[page % widget.slides.length]),
                ),
              ),
            ),
          );
        }),
        if (widget.slides.length > 1)
          SizedBox(
            height: 40,
            child: Stack(
              alignment: AlignmentDirectional.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: canPlay ? 44 : 0),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var index = 0;
                            index < widget.slides.length;
                            index++)
                          Semantics(
                            selected: index == _selected,
                            button: true,
                            label: 'عرض ${widget.slides[index].title}',
                            child: InkWell(
                              onTap: () => _goTo(index),
                              borderRadius: BorderRadius.circular(14),
                              child: SizedBox(
                                width: 24,
                                height: 36,
                                child: Center(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: index == _selected ? 16 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: index == _selected
                                          ? Y.ink
                                          : Y.ink.withValues(alpha: .24),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (canPlay)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                      tooltip: _paused
                          ? 'تشغيل التبديل التلقائي'
                          : 'إيقاف التبديل التلقائي',
                      color: Y.ink,
                      iconSize: 18,
                      onPressed: () {
                        setState(() => _paused = !_paused);
                        _schedule();
                      },
                      icon: Icon(_paused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.slide});

  final HomeBannerSlide slide;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: slide.background,
      child: InkWell(
        onTap: slide.onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              slide.image,
              fit: BoxFit.cover,
              alignment: Alignment.centerLeft,
              excludeFromSemantics: true,
              errorBuilder: (_, error, trace) => const SizedBox.shrink(),
            ),
            if (slide.imageUrl case final url?)
              Image.network(
                url,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, error, trace) => const SizedBox.shrink(),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [
                    Color(0xB0000000),
                    Color(0x52000000),
                    Colors.transparent
                  ],
                  stops: [0, .46, .68],
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: .57,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 3, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          slide.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              kufi(19, w: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                      if (slide.subtitle case final subtitle?)
                        Flexible(
                          child: Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: plex(12,
                                color: const Color(0xFFFAEEDF), height: 1.35),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
