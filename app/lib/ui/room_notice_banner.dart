import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/profiles.dart';
import 'svga.dart';
import 'widgets.dart';

class RoomNotice {
  RoomNotice.fromJson(Map json)
      : id = json['id'] as String,
        roomId = json['roomId'] as String,
        roomTitle = json['roomTitle'] as String,
        roomStatus = json['roomStatus'] as String? ?? 'open',
        privateRoom = json['privateRoom'] == true,
        entryLocked = json['entryLocked'] == true,
        kind = json['kind'] as String,
        uid = json['uid'] as String,
        recipientUid = json['recipientUid'] as String?,
        giftName = json['giftName'] as String?,
        amount = (json['amount'] as num).toInt(),
        assetUrl = json['assetUrl'] as String?;

  final String id, roomId, roomTitle, kind, uid, roomStatus;
  final bool privateRoom, entryLocked;
  final String? recipientUid, giftName, assetUrl;
  final int amount;
}

enum RoomNoticeLayout {
  ruby,
  amber,
  custom;

  // Admin uploads receive UUID filenames. Recognize the exported stage and
  // sprite contract, regardless of which event the admin assigns it to.
  static RoomNoticeLayout identify(
      double width, double height, Set<String> keys) {
    if (width != 1682 ||
        height != 448 ||
        !keys.containsAll(const {'body', 'beam', 'star'})) {
      return custom;
    }
    if (keys.containsAll(const {'crest', 'tail', 'socket'})) return ruby;
    return keys.length == 3 ? amber : custom;
  }
}

class RoomNoticeBanner extends StatefulWidget {
  const RoomNoticeBanner({super.key, required this.notice, this.onTap});
  static const duration = Duration(seconds: 6);
  final RoomNotice notice;
  final VoidCallback? onTap;

  @override
  State<RoomNoticeBanner> createState() => _RoomNoticeBannerState();
}

class _RoomNoticeBannerState extends State<RoomNoticeBanner>
    with SingleTickerProviderStateMixin {
  late final _time =
      AnimationController(vsync: this, duration: RoomNoticeBanner.duration);
  bool? _reduced;
  RoomNoticeLayout _layout = RoomNoticeLayout.custom;
  String get _url => widget.notice.assetUrl?.trim() ?? '';

  @override
  void initState() {
    super.initState();
    _readLayout();
  }

  @override
  void didUpdateWidget(RoomNoticeBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notice.assetUrl != widget.notice.assetUrl) {
      _layout = RoomNoticeLayout.custom;
      _readLayout();
    }
    if (oldWidget.notice.id != widget.notice.id && _reduced == false) {
      _time.forward(from: 0);
    }
  }

  Future<void> _readLayout() async {
    final url = _url;
    if (url.isEmpty) return;
    try {
      // SvgaView shares this cached future, including the in-flight download.
      final movie = await SvgaMovie.loadUrl(url);
      if (!mounted || url != _url) return;
      final layout = RoomNoticeLayout.identify(
          movie.viewW, movie.viewH, movie.png.keys.toSet());
      if (layout != _layout) setState(() => _layout = layout);
    } catch (_) {
      // Keep the readable fallback when the admin asset is unavailable.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced == reduced) return;
    _reduced = reduced;
    if (reduced) {
      _time.value = .5;
    } else {
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final status = notice.roomStatus == 'closed'
        ? ' · أُغلقت الغرفة'
        : notice.privateRoom
            ? ' · خاصة'
            : notice.entryLocked
                ? ' · الدخول مقيّد'
                : '';
    final win = notice.kind == 'win';
    final sender = Profiles.peek(notice.uid)?.name ?? 'عضو';
    final receiver = Profiles.peek(notice.recipientUid ?? '')?.name;
    final amount = groupedNumber(notice.amount);
    final room = notice.roomTitle + status;
    final event = win
        ? 'ربح $amount كوينز'
        : 'أرسل ${notice.giftName ?? 'هدية'}${receiver == null ? '' : ' إلى $receiver'}';
    final url = _url;
    final amber = _layout == RoomNoticeLayout.amber;
    final custom = _layout == RoomNoticeLayout.custom;
    final y = amber || custom ? 56.0 : 65.5;
    final placeholder = Align(
      alignment: custom || amber ? Alignment.center : const Alignment(0, .25),
      child: Container(
        width: 375,
        height: amber ? 50 : 36,
        decoration: BoxDecoration(
          color: amber ? const Color(0xffaa4906) : const Color(0xff770819),
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
    final detail = win && !custom ? 'ربح في $room' : '$event  ·  $room';
    final line = amber ? detail : '$sender  $detail';
    final stage = SizedBox(
      width: 420.5,
      height: 112,
      child: Stack(children: [
        Positioned.fill(
            child: TickerMode(
          enabled: !_reduced!,
          child: url.isEmpty
              ? placeholder
              : SvgaView(url: url, placeholder: placeholder),
        )),
        if (!custom) ...[
          Positioned(
            left: amber ? 336.25 : 329.25,
            top: y - (amber ? 30.25 : 27.25),
            child: Avatar(
                name: sender, key2: notice.uid, size: amber ? 60.5 : 54.5),
          ),
          Positioned(
            left: amber ? 24 : 46,
            top: y - (amber ? 25 : 15),
            width: amber ? 60 : 67,
            height: amber ? 50 : 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Flex(
                  direction: amber ? Axis.vertical : Axis.horizontal,
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.ltr,
                  children: [
                    Image.asset('assets/icons/ic_coin.webp',
                        width: 21, height: 21),
                    Text(amount,
                        style: _lettering(amber ? 21 : 18,
                            color: const Color(0xfffff3b1))),
                  ]),
            ),
          ),
        ],
        Positioned(
          left: custom
              ? 51
              : amber
                  ? 109
                  : 118.5,
          right: custom
              ? 51
              : amber
                  ? 106
                  : 99,
          top: y - (amber ? 18 : 15),
          height: amber ? 36 : 30,
          child: Column(children: [
            if (amber)
              SizedBox(
                  height: 18,
                  child: Text(sender,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _lettering(15))),
            Expanded(
                child: _reduced!
                    ? Center(
                        child: Text(line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _lettering(amber ? 14 : 16)))
                    : ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: const LinearGradient(
                          colors: [
                            Colors.transparent,
                            Colors.white,
                            Colors.white,
                            Colors.transparent
                          ],
                          stops: [0, .04, .96, 1],
                        ).createShader,
                        child: Flow(
                          delegate: _NoticeTicker(_time),
                          children: [
                            Text(line,
                                maxLines: 1,
                                softWrap: false,
                                style: _lettering(amber ? 14 : 17))
                          ],
                        ))),
          ]),
        ),
      ]),
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AnimatedBuilder(
            animation: _time,
            child: Semantics(
              button: widget.onTap != null,
              label: '$sender $event، $room${win ? '' : '، $amount كوينز'}',
              onTap: widget.onTap,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: widget.onTap,
                behavior: HitTestBehavior.opaque,
                child: AspectRatio(
                    aspectRatio: 1682 / 448,
                    child: FittedBox(
                        child: MediaQuery.withNoTextScaling(child: stage))),
              ),
            ),
            builder: (_, child) {
              final t = _time.value;
              final x = t < .07
                  ? -1.16 * (1 - Curves.easeOutCubic.transform(t / .07))
                  : t > .93
                      ? 1.16 *
                          Curves.easeInCubic
                              .transform(((t - .93) / .07).clamp(0.0, 1.0))
                      : 0.0;
              return FractionalTranslation(
                  translation: Offset(x, 0), child: child);
            },
          ),
        ),
      ),
    );
  }

  TextStyle _lettering(double size, {Color color = Colors.white}) =>
      plex(size, w: FontWeight.w700, color: color, height: 1.12).copyWith(
        shadows: const [
          Shadow(color: Color(0xff6b2300), blurRadius: 3, offset: Offset(0, 1)),
          Shadow(color: Color(0x996b2300), blurRadius: 1),
        ],
      );
}

// Keep the start of RTL text visible, then reveal the rest inside the slot.
class _NoticeTicker extends FlowDelegate {
  _NoticeTicker(this.time) : super(repaint: time);
  final Animation<double> time;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints(maxHeight: constraints.maxHeight);

  @override
  void paintChildren(FlowPaintingContext context) {
    final child = context.getChildSize(0)!;
    final space = context.size.width - child.width - 18;
    final progress = const Interval(.22, .86).transform(time.value);
    final entrance = const Interval(.05, .18, curve: Curves.easeOutCubic)
        .transform(time.value);
    final dx = 9 +
        (space >= 0 ? space / 2 : space * (1 - progress)) -
        context.size.width * (1 - entrance);
    context.paintChild(0,
        transform: Matrix4.translationValues(
            dx, (context.size.height - child.height) / 2, 0));
  }

  @override
  bool shouldRepaint(_NoticeTicker oldDelegate) => oldDelegate.time != time;
}

Future<bool> confirmRoomNoticeJump(
  BuildContext context, {
  required String target,
  required bool isOwner,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('مغادرة الغرفة', style: kufi(17)),
            content: Text(
              'هل تريد مغادرة هذه الغرفة والذهاب إلى «$target»؟'
              '${isOwner ? '\nستُغلق غرفتك الحالية عند المغادرة.' : ''}',
              style: plex(14),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('إلغاء')),
              FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('اذهب')),
            ],
          ),
        ),
      ) ??
      false;
}

Future<String?> roomNoticePassword(BuildContext context,
    {required String title}) async {
  final password = TextEditingController();
  final route = DialogRoute<String>(
    context: context,
    builder: (dialog) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text('غرفة خاصة', style: kufi(17)),
        content: TextField(
          controller: password,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: 'كلمة مرور $title'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (password.text.length == 6) {
                Navigator.pop(dialog, password.text);
              }
            },
            child: const Text('اذهب'),
          ),
        ],
      ),
    ),
  );
  try {
    return await Navigator.of(context).push(route);
  } finally {
    await route.completed;
    password.dispose();
  }
}
