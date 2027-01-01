import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'widgets.dart';
import '../core/vip_styles.dart';
import 'vip_skins.dart';
import 'store_effects.dart';
import 'chat_screen.dart';
import 'moments_screen.dart';
import 'public_profile_screen.dart';

int _rank(String r) => r == 'owner' ? 3 : (r == 'moderator' ? 2 : 1);

/// بطاقة مستخدم على مقعد: الاسم والمستويات والمتابعة، وأدوات الإدارة (كتم/طرد/مشرف) لمن رتبته أعلى.
class UserSheet extends StatefulWidget {
  final String roomId, myRole, me;
  final Seat? seat;
  final String uid;
  final bool owner;
  const UserSheet(
      {super.key,
      required this.roomId,
      required this.myRole,
      required this.uid,
      required this.owner,
      required this.seat,
      required this.me});
  @override
  State<UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends State<UserSheet> {
  String name = '';
  LevelInfo? wealth, charm;
  List<StoreEffect> _storeEffects = [];
  bool? follows;
  bool busy = false;
  String get role => widget.owner ? 'owner' : widget.seat?.role ?? 'member';
  String? frame;
  String? publicId;
  int? followers, following;
  int tab = 0;
  List<String>? photos;
  bool photoError = false;

  String get uid => widget.uid;
  bool get canModerate =>
      uid != widget.me &&
      widget.seat != null &&
      _rank(widget.myRole) >= 2 &&
      _rank(widget.myRole) > _rank(role);
  bool get isOwner => widget.myRole == 'owner';

  @override
  void initState() {
    super.initState();
    name = Profiles.peek(uid)?.name ?? '';
    _load();
  }

  Future<void> _load() async {
    await Future.wait([
      _hydrate(),
      _fetch('levels', (lv) {
        wealth = LevelInfo.fromJson(lv['wealth'] as Map);
        charm = LevelInfo.fromJson(lv['charm'] as Map);
      }),
      _fetch('social', (so) {
        follows = so['iFollow'] == true;
        followers = (so['followers'] as num?)?.toInt();
        following = (so['followingCount'] as num?)?.toInt();
        publicId = so['publicId']?.toString();
        frame = so['frame'] as String?;
        _storeEffects = StoreEffect.decode(so['effects']);
      }),
    ]);
  }

  Future<void> _hydrate() async {
    await Future.wait([
      VipStyles.prefetch([widget.me, uid]).then((_) {
        if (mounted) setState(() {});
      }),
      Profiles.get(uid).then((u) {
        if (mounted) setState(() => name = u.name);
      }),
    ]);
  }

  Future<void> _fetch(String section, void Function(Map) apply) async {
    try {
      final result = await Api.i.get('/users/$uid/$section') as Map;
      if (mounted) setState(() => apply(result));
    } catch (_) {
      if (mounted && section == 'photos') setState(() => photoError = true);
    }
  }

  void _photos() {
    setState(() => photoError = false);
    _fetch('photos', (r) {
      photos = (r['photos'] as List)
          .whereType<Map>()
          .map((p) => p['url'])
          .whereType<String>()
          .toList();
    });
  }

  Future<void> _run(Future<void> Function() f,
      {String? done, bool close = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await f();
      if (!mounted) return;
      if (done != null) toast(context, done);
      if (close) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _lvl(String label, int n) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: C.surface2, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: plex(11.5, color: C.muted)),
          const SizedBox(width: 6),
          Text('$n', style: plex(12, w: FontWeight.w600, color: C.amber)),
        ]),
      );

  Widget _action(String label, VoidCallback onTap, {bool danger = false}) =>
      GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: danger ? const Color(0xffffefef) : const Color(0xffeff3f7),
              borderRadius: BorderRadius.circular(14)),
          child: Text(label,
              style:
                  plex(14, w: FontWeight.w500, color: danger ? C.red : Y.ink)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final card = _storeEffects.where((e) => e.kind == 'card').firstOrNull?.url;
    final vip = VipStyles.peek(uid);
    final self = uid == widget.me;
    final vipKick = widget.seat != null &&
        role == 'member' &&
        widget.myRole == 'member' &&
        widget.me != uid &&
        (VipStyles.peek(widget.me)?.has('kick_users') ?? false);
    final immune = !isOwner && (vip?.has('kick_immunity') ?? false);
    final badges =
        _storeEffects.where((e) => e.kind == 'ring' || e.kind == 'title');
    void openProfile() => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => PublicProfileScreen(uid: uid)));
    return DraggableScrollableSheet(
        expand: false,
        initialChildSize: .68,
        minChildSize: .38,
        maxChildSize: .96,
        snap: true,
        snapSizes: const [.68],
        builder: (_, controller) => ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            child: ColoredBox(
              color: Colors.white,
              child: ListView(
                  controller: controller,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.paddingOf(context).bottom + 28),
                  children: [
                    RoomProfileCover(
                      uid: uid,
                      name: name,
                      vip: vip,
                      card: card,
                      frame: widget.seat?.frame ?? frame,
                      publicId: publicId,
                      followers: followers,
                      following: following,
                      role: role,
                      onOpen: openProfile,
                    ),
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(children: [
                          for (final entry in const [
                            'الملف',
                            'اللحظات',
                            'الألبوم'
                          ].asMap().entries)
                            Expanded(
                                child: InkWell(
                              onTap: () {
                                setState(() => tab = entry.key);
                                if (tab == 2 && photos == null) _photos();
                              },
                              child: Column(children: [
                                const SizedBox(height: 12),
                                Text(entry.value,
                                    style: plex(15,
                                        color:
                                            tab == entry.key ? Y.ink : Y.muted,
                                        w: FontWeight.w700)),
                                const SizedBox(height: 7),
                                AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    height: 4,
                                    width: 26,
                                    decoration: BoxDecoration(
                                        color: tab == entry.key
                                            ? const Color(0xffffc545)
                                            : Colors.transparent,
                                        borderRadius:
                                            BorderRadius.circular(4))),
                                const SizedBox(height: 11),
                              ]),
                            )),
                        ])),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (tab == 0) ...[
                                Row(children: [
                                  if (!self) ...[
                                    Expanded(
                                        child: FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    const Color(0xff157663),
                                                foregroundColor: Colors.white,
                                                minimumSize: const Size(0, 48)),
                                            icon: Icon(
                                                follows == true
                                                    ? Icons.check
                                                    : Icons.person_add_alt_1,
                                                size: 18),
                                            onPressed: follows == null || busy
                                                ? null
                                                : () => _run(() async {
                                                      if (follows!) {
                                                        await Api.i.delete(
                                                            '/follows/$uid');
                                                      } else {
                                                        await Api.i.put(
                                                            '/follows/$uid');
                                                      }
                                                      if (!mounted) return;
                                                      setState(() {
                                                        follows = !follows!;
                                                        if (followers != null) {
                                                          followers =
                                                              (followers! +
                                                                      (follows!
                                                                          ? 1
                                                                          : -1))
                                                                  .clamp(0,
                                                                      2147483647)
                                                                  .toInt();
                                                        }
                                                      });
                                                    }),
                                            label: FittedBox(
                                                child: Text(follows == true
                                                    ? 'إلغاء المتابعة'
                                                    : 'متابعة')))),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: _action(
                                            'مراسلة',
                                            () => Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                    builder: (_) => ChatScreen(
                                                        peerUid: uid,
                                                        peerName: name))))),
                                  ] else
                                    Expanded(
                                        child: _action(
                                            'ملفي الشخصي', openProfile)),
                                ]),
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [
                                        Color(0xfffff8e3),
                                        Color(0xfffffdf8)
                                      ]),
                                      border: Border.all(
                                          color: const Color(0xfff5e6c5)),
                                      borderRadius: BorderRadius.circular(18)),
                                  child: Column(children: [
                                    Row(children: [
                                      Expanded(
                                          child: Text('المستويات',
                                              style: kufi(14, color: Y.ink))),
                                      TextButton(
                                          onPressed: openProfile,
                                          child: Text('الملف الكامل ‹',
                                              style: plex(14,
                                                  color: const Color(
                                                      0xff86521b)))),
                                    ]),
                                    Wrap(spacing: 8, runSpacing: 6, children: [
                                      if (wealth != null)
                                        _lvl('الثروة', wealth!.level),
                                      if (charm != null)
                                        _lvl('الجاذبية', charm!.level),
                                      for (final effect in badges)
                                        StoreEffectBadge(effect: effect),
                                    ]),
                                  ]),
                                ),
                                if (canModerate) ...[
                                  const SizedBox(height: 8),
                                  _action(
                                      'كتم الميكروفون',
                                      () => _run(() async {
                                            await Api.i.post(
                                                '/rooms/${widget.roomId}/members/$uid/mute');
                                          }, done: 'تم الكتم', close: true)),
                                  if (isOwner) ...[
                                    const SizedBox(height: 8),
                                    _action(
                                        role == 'moderator'
                                            ? 'إزالة الإشراف'
                                            : 'تعيين مشرفاً',
                                        () => _run(() async {
                                              if (role == 'moderator') {
                                                await Api.i.delete(
                                                    '/rooms/${widget.roomId}/moderators/$uid');
                                              } else {
                                                await Api.i.put(
                                                    '/rooms/${widget.roomId}/moderators/$uid');
                                              }
                                            },
                                                done: 'تم التحديث',
                                                close: true)),
                                  ],
                                ],
                                if (canModerate &&
                                    !immune &&
                                    (isOwner ||
                                        vip?.has('ban_protection') !=
                                            true)) ...[
                                  const SizedBox(height: 8),
                                  _action('حظر من الغرفة', () async {
                                    final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                                title: Text(
                                                    'حظر $name من الغرفة؟'),
                                                actions: [
                                                  TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                              ctx, false),
                                                      child:
                                                          const Text('تراجع')),
                                                  TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                              ctx, true),
                                                      child: const Text('حظر'))
                                                ]));
                                    if (ok != true || !mounted) return;
                                    await _run(() async {
                                      await Api.i.post(
                                          '/rooms/${widget.roomId}/members/$uid/kick',
                                          body: {'ban': true});
                                    }, done: 'تم الحظر', close: true);
                                  }, danger: true),
                                ],
                                if ((canModerate || vipKick) && !immune) ...[
                                  const SizedBox(height: 8),
                                  _action(
                                      'طرد من الغرفة',
                                      () => _run(() async {
                                            await Api.i.post(
                                                '/rooms/${widget.roomId}/members/$uid/kick',
                                                body: {'ban': false});
                                          }, done: 'تم الطرد', close: true),
                                      danger: true),
                                ],
                              ],
                              if (tab == 1) MomentsList(uid: uid),
                              if (tab == 2)
                                if (photoError)
                                  TextButton(
                                      onPressed: _photos,
                                      child: const Text('إعادة المحاولة'))
                                else if (photos == null)
                                  const Center(
                                      child: CircularProgressIndicator())
                                else if (photos!.isEmpty)
                                  Center(
                                      child: Text('لا توجد صور',
                                          style: plex(15, color: Y.muted)))
                                else
                                  GridView.count(
                                      crossAxisCount: 3,
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      mainAxisSpacing: 6,
                                      crossAxisSpacing: 6,
                                      padding: EdgeInsets.zero,
                                      children: [
                                        for (final url in photos!)
                                          ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              child: Image.network(url,
                                                  fit: BoxFit.cover,
                                                  cacheWidth: 480,
                                                  errorBuilder: (_, __, ___) =>
                                                      const Icon(
                                                          Icons
                                                              .broken_image_outlined,
                                                          color: Y.muted)))
                                      ]),
                            ])),
                  ]),
            )));
  }
}

class RoomProfileCover extends StatelessWidget {
  final String uid, name, role;
  final String? frame, card, publicId;
  final VipStyle? vip;
  final int? followers, following;
  final VoidCallback onOpen;

  const RoomProfileCover(
      {super.key,
      required this.uid,
      required this.name,
      required this.role,
      this.vip,
      this.card,
      this.frame,
      this.publicId,
      this.followers,
      this.following,
      required this.onOpen});

  Widget _count(String title, int? count) => Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        FittedBox(
            child: Text(count?.toString() ?? '—',
                style: plex(18, w: FontWeight.w800, color: Colors.white))),
        FittedBox(child: Text(title, style: plex(12, color: Colors.white))),
      ]));

  @override
  Widget build(BuildContext context) {
    final style = vip;
    final photo = Profiles.peek(uid)?.photo;
    final wings = style != null && style.has('profile_effect');
    final wide = style != null && style.has('animated_cover');
    return Stack(children: [
      Positioned.fill(
          child: DecoratedBox(
              decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [
                Color(0xff143d51),
                Color(0xff367f83),
                Color(0xffc1cfbe)
              ], begin: Alignment.topRight, end: Alignment.bottomLeft)),
              child: Stack(fit: StackFit.expand, children: [
                if (card != null)
                  StoreCardBackdrop(url: card!)
                else if (wide)
                  VipBackdrop(style)
                else if (wings)
                  VipBackdrop(style, card: true)
                else if (photo != null && photo.isNotEmpty)
                  Image.network(photo,
                      fit: BoxFit.cover,
                      cacheWidth: 900,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                const DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.centerRight,
                            end: Alignment.centerLeft,
                            colors: [Color(0x99080814), Color(0x08080814)]))),
                const DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                      Color(0x00000000),
                      Color(0x00000000),
                      Colors.white
                    ],
                            stops: [
                      0,
                      .74,
                      1
                    ]))),
              ]))),
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(children: [
            Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white70,
                    borderRadius: BorderRadius.circular(8))),
            const SizedBox(height: 12),
            if (wings)
              GestureDetector(
                  onTap: onOpen, child: VipPortrait(style, uid, name))
            else
              Row(children: [
                GestureDetector(
                    onTap: onOpen,
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: DecoratedBox(
                            decoration: const BoxDecoration(
                                shape: BoxShape.circle, color: Colors.white),
                            child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Avatar(
                                    name: name,
                                    key2: uid,
                                    size: 60,
                                    frame: frame,
                                    frameUrl: style?.frameUrl))))),
                const Spacer(),
                IconButton.filledTonal(
                    tooltip: 'إغلاق',
                    style:
                        IconButton.styleFrom(backgroundColor: Colors.black26),
                    onPressed: () => Navigator.maybePop(context),
                    icon:
                        const Icon(Icons.close, color: Colors.white, size: 18)),
              ]),
            Align(
                alignment:
                    wings ? Alignment.center : AlignmentDirectional.centerStart,
                child: GestureDetector(
                    onTap: onOpen,
                    child: Column(
                        crossAxisAlignment: wings
                            ? CrossAxisAlignment.center
                            : CrossAxisAlignment.start,
                        children: [
                          VipName(name.isEmpty ? '…' : name, style,
                              kufi(19, color: Colors.white, w: FontWeight.w800),
                              decorated: false),
                          Wrap(spacing: 8, children: [
                            if (publicId != null)
                              Text('ID $publicId',
                                  textDirection: TextDirection.ltr,
                                  style: plex(13,
                                      color: style?.idColor ?? Colors.white)),
                            if (role == 'owner' || role == 'moderator')
                              Text(role == 'owner' ? 'المضيف' : 'مشرف',
                                  style: plex(13, color: Colors.white)),
                          ]),
                        ]))),
            const SizedBox(height: 18),
            Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: const Color(0xaa171621)),
                child: Row(children: [
                  _count('المتابعون', followers),
                  _count('يتابع', following),
                  if (style != null && style.has('vip_icon'))
                    _count('VIP', style.level),
                ])),
            const SizedBox(height: 12),
          ])),
      if (wings)
        PositionedDirectional(
            end: 10,
            top: 18,
            child: IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close, color: Colors.white))),
    ]);
  }
}
