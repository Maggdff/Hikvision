import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'tabletop/models.dart';
import 'tabletop/view.dart';
import 'widgets.dart';

const _ice = Color(0xff56f2ea);
const _rose = Color(0xffff638b);
const _gold = Color(0xfff5cf81);
const _muted = Color(0xffb6c3e0);

class OrbitJewel extends StatelessWidget {
  final int side;
  final double angle;
  const OrbitJewel(this.side, {super.key, this.angle = 0});
  @override
  Widget build(BuildContext context) => TableObject(TableModels.jewel(side),
      pitch: 1.36 - angle * .75,
      roll: (side == 0 ? -.08 : .08) + angle,
      zoom: .99,
      dynamicView: angle != 0,
      flat: Icon(side == 0 ? Icons.add_circle_rounded : Icons.adjust_rounded,
          color: side == 0 ? _ice : _rose));
}

class OrbitBoard extends StatefulWidget {
  final Map board;
  final String me;
  final bool busy;
  final int seconds;
  final String Function(String) name;
  final ValueChanged<Map<String, dynamic>> onAction;
  final VoidCallback? onAgain;
  const OrbitBoard(
      {super.key,
      required this.board,
      required this.me,
      required this.busy,
      required this.seconds,
      required this.name,
      required this.onAction,
      this.onAgain});
  @override
  State<OrbitBoard> createState() => _OrbitBoardState();
}

class _OrbitBoardState extends State<OrbitBoard>
    with SingleTickerProviderStateMixin {
  late final fall = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 510), value: 1);
  bool pull = false;
  Map get b => widget.board;
  List<String> get players => (b['players'] as List).cast<String>();
  List get columns => b['columns'] as List;
  int get side => players.indexOf(widget.me);
  bool get myTurn =>
      side >= 0 && b['turnUid'] == widget.me && b['result'] == null;
  bool get mayPull =>
      myTurn &&
      b['pull'][side] == true &&
      columns.any((c) => c.isNotEmpty && c.first == side);

  @override
  void didUpdateWidget(OrbitBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.board['moves'] != b['moves']) {
      pull = false;
      if (!MediaQuery.disableAnimationsOf(context) &&
          b['moves'] == oldWidget.board['moves'] + 1) {
        fall.forward(from: 0);
      } else {
        fall.value = 1;
      }
    }
    if (!mayPull) pull = false;
  }

  @override
  void dispose() {
    fall.dispose();
    super.dispose();
  }

  Future<void> _resign() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('هل تنسحب من الجولة؟'),
                content: const Text('سيُحتسب الفوز لمنافسك.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('متابعة اللعب')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('انسحاب')),
                ]));
    if (ok == true && mounted && b['result'] == null && !widget.busy) {
      widget.onAction({'type': 'resign'});
    }
  }

  Widget _player(int i) {
    final id = players[i];
    final current = b['turnUid'] == id || b['winnerUid'] == id;
    final color = i == 0 ? _ice : _rose;
    return Expanded(
        child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: current
                    ? color.withValues(alpha: .13)
                    : const Color(0xff181f39),
                border: Border.all(
                    width: 1.3,
                    color: current ? color : const Color(0xff2c3655))),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(children: [
              SizedBox.square(dimension: 36, child: OrbitJewel(i)),
              const SizedBox(width: 5),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(widget.name(id),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: plex(15, w: FontWeight.w700)),
                    Text(b['pull'][i] ? 'سحب متاح' : 'استُخدم السحب',
                        style: plex(11, color: color)),
                  ])),
            ])));
  }

  Widget _grid(double width) {
    final cell = width / 7;
    final last = b['last'] as Map?;
    final win = (b['lines'] as List).cast<int>().toSet();
    final legal = <bool>[
      for (final c in columns)
        myTurn &&
            !widget.busy &&
            (pull ? c.isNotEmpty && c.first == side : c.length < 6)
    ];
    final accent = side == 1 ? _rose : _ice;
    final panel = Container(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(cell * .39),
            gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xff33587b),
                  Color(0xff233251),
                  Color(0xff1b2444),
                  Color(0xff3f3a6b)
                ]),
            border: Border.all(color: const Color(0xff768cb6), width: 1.2),
            boxShadow: const [
          BoxShadow(
              color: Color(0xaa030614), offset: Offset(0, 10), blurRadius: 19),
          BoxShadow(color: Color(0xff161a35), offset: Offset(0, 5)),
        ]));
    return Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
            width: width,
            height: cell * 6.67,
            child: Stack(children: [
              Positioned(
                  left: 0, right: 0, bottom: 0, height: cell * 6, child: panel),
              for (int x = 0; x < 7; x++)
                Positioned(
                    left: x * cell,
                    width: cell,
                    bottom: 0,
                    top: 0,
                    child: Stack(children: [
                      if (legal[x])
                        Align(
                            alignment: Alignment.topCenter,
                            child: Icon(
                                pull
                                    ? Icons.keyboard_double_arrow_down_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: pull ? _gold : accent,
                                size: cell * .62)),
                      for (int y = 0; y < 6; y++)
                        Positioned(
                            left: cell * .057,
                            bottom: (y + .057) * cell,
                            width: .886 * cell,
                            height: .886 * cell,
                            child: DecoratedBox(
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xff0c1229),
                                    border: Border.all(
                                        width:
                                            win.contains(y * 7 + x) ? 2 : 1.2,
                                        color: win.contains(y * 7 + x)
                                            ? _gold
                                            : pull && legal[x] && y == 0
                                                ? _gold
                                                : x == last?['column'] &&
                                                        y ==
                                                            columns[x].length -
                                                                1
                                                    ? const Color(0xffd6eaff)
                                                    : const Color(0xff506386)),
                                    boxShadow: [
                                  const BoxShadow(
                                      color: Color(0x665675a1),
                                      offset: Offset(0, 1.8)),
                                  if (win.contains(y * 7 + x))
                                    const BoxShadow(
                                        color: Color(0xbaffb84d),
                                        blurRadius: 12)
                                ]))),
                    ])),
              Positioned.fill(
                  child: ClipRect(
                      child: AnimatedBuilder(
                          animation: fall,
                          builder: (_, child) {
                            final t = fall.value;
                            final h = 1 - Curves.bounceOut.transform(t);
                            final isPull = last?['type'] == 'pull';
                            final col = last?['column'] as int?;
                            final pieces = <Widget>[];
                            for (int x = 0; x < 7; x++) {
                              final stack = columns[x] as List;
                              for (int y = 0; y < stack.length; y++) {
                                final moving = t < 1 &&
                                    col == x &&
                                    (isPull || y == stack.length - 1);
                                final rise =
                                    moving ? h * (isPull ? 1 : 6 - y) : 0;
                                pieces.add(Positioned(
                                    key: ValueKey(y * 7 + x),
                                    left: x * cell,
                                    bottom: (y + rise) * cell,
                                    width: cell,
                                    height: cell,
                                    child: OrbitJewel(stack[y] as int,
                                        angle: moving
                                            ? math.sin(math.pi * t)
                                            : 0)));
                              }
                            }
                            if (isPull && t < .6 && col != null) {
                              pieces.add(Positioned(
                                  left: col * cell,
                                  bottom: -t * 1.8 * cell,
                                  width: cell,
                                  height: cell,
                                  child: OrbitJewel(last!['side'] as int,
                                      angle: t)));
                            }
                            return Stack(children: pieces);
                          }))),
              for (int x = 0; x < 7; x++)
                Positioned(
                    left: x * cell,
                    width: cell,
                    bottom: 0,
                    top: 0,
                    child: Semantics(
                        label: 'العمود ${x + 1}، ${columns[x].length} من ٦',
                        button: true,
                        enabled: legal[x],
                        child: GestureDetector(
                            key: ValueKey('orbit-$x'),
                            behavior: HitTestBehavior.opaque,
                            onTap: !legal[x]
                                ? null
                                : () {
                                    if (!fall.isAnimating) {
                                      widget.onAction({
                                        'type': pull ? 'pull' : 'drop',
                                        'column': x
                                      });
                                    }
                                  }))),
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final over = b['result'] != null;
    final winner = b['winnerUid'] as String?;
    final label = over
        ? (winner == null
            ? 'تعادل'
            : winner == widget.me
                ? 'فزت بالجولة'
                : 'فاز ${widget.name(winner)}')
        : myTurn
            ? (pull ? 'اختر جوهرتك السفلية' : 'دورك، اختر عمودًا')
            : 'دور ${widget.name(b['turnUid'] as String)}';
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
                gradient: RadialGradient(
                    center: Alignment(0, -.25),
                    radius: .85,
                    colors: [
                  Color(0xff17375a),
                  Color(0xff10152e),
                  Color(0xff090d1e)
                ])),
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 26),
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 496),
                        child: Column(children: [
                          Row(children: [
                            _player(0),
                            const SizedBox(width: 8),
                            _player(1)
                          ]),
                          const SizedBox(height: 16),
                          Text(label,
                              style:
                                  kufi(17, color: over ? _gold : Colors.white),
                              textAlign: TextAlign.center),
                          if (!over) ...[
                            const SizedBox(height: 10),
                            ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                    value: (widget.seconds / 35).clamp(0, 1),
                                    color: widget.seconds < 8 ? _rose : _ice,
                                    backgroundColor: Colors.white12,
                                    minHeight: 3)),
                          ],
                          const SizedBox(height: 8),
                          LayoutBuilder(
                              builder: (_, size) => _grid(size.maxWidth)),
                          const SizedBox(height: 21),
                          if (!over && side >= 0)
                            Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 10,
                                children: [
                                  FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                          backgroundColor: pull ? _gold : _ice,
                                          foregroundColor:
                                              const Color(0xff0b1931)),
                                      onPressed: mayPull && !widget.busy
                                          ? () => setState(() => pull = !pull)
                                          : null,
                                      icon: Icon(pull
                                          ? Icons.close
                                          : Icons
                                              .vertical_align_bottom_rounded),
                                      label: Text(
                                          pull ? 'إلغاء السحب' : 'سحب جوهرة',
                                          style: plex(14,
                                              color: widget.busy || !mayPull
                                                  ? _muted
                                                  : const Color(0xff0b1931),
                                              w: FontWeight.w600))),
                                  TextButton(
                                      onPressed: widget.busy ? null : _resign,
                                      child: Text('انسحاب',
                                          style: plex(14, color: _muted))),
                                ]),
                          if (over && widget.onAgain != null)
                            FilledButton(
                                onPressed: widget.busy ? null : widget.onAgain,
                                style: FilledButton.styleFrom(
                                    backgroundColor: _gold),
                                child: Text('فتح طاولة جديدة',
                                    style: plex(14,
                                        color: const Color(0xff0b1931),
                                        w: FontWeight.w700))),
                          const SizedBox(height: 9),
                          Text(
                              switch (b['result']) {
                                'timeout' => 'انتهت مهلة اللعب.',
                                'resign' => 'انتهت الجولة بالانسحاب.',
                                'line' => 'اكتمل صف من أربع جواهر.',
                                'draw' =>
                                  'امتلأت اللوحة أو اكتمل صفّان للّاعبَين معًا.',
                                _ =>
                                  'صِل أربع جواهر أفقيًا أو عموديًا أو قطريًا. مرة واحدة في الجولة، يمكنك سحب جوهرتك السفلية بدل إسقاط جوهرة. لديك ٣٥ ثانية لكل دور.',
                              },
                              textAlign: TextAlign.center,
                              style: plex(13, color: _muted, height: 1.65)),
                        ]))))));
  }
}
