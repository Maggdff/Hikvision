import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import '../core/profiles.dart';
import 'widgets.dart';
import '../core/vip_styles.dart';
import 'vip_skins.dart';
import 'store_effects.dart';

int _rank(String r) => r == 'owner' ? 3 : (r == 'moderator' ? 2 : 1);

/// بطاقة مستخدم على مقعد: الاسم والمستويات والمتابعة، وأدوات الإدارة (كتم/طرد/مشرف) لمن رتبته أعلى.
class UserSheet extends StatefulWidget {
  final String roomId, myRole, me;
  final Seat seat;
  const UserSheet({super.key, required this.roomId, required this.myRole, required this.seat,required this.me});
  @override
  State<UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends State<UserSheet> {
  String name = '';
  LevelInfo? wealth, charm;
  List<StoreEffect> _storeEffects = [];
  bool? follows;
  bool busy = false;
  late String role = widget.seat.role;

  String get uid => widget.seat.uid;
  bool get canModerate => _rank(widget.myRole) >= 2 && _rank(widget.myRole) > _rank(role);
  bool get isOwner => widget.myRole == 'owner';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await VipStyles.prefetch([widget.me,uid]);
    final u = await Profiles.get(uid);
    if (mounted) setState(() => name = u.name);
    try {
      final lv = await Api.i.get('/users/$uid/levels') as Map;
      final so = await Api.i.get('/users/$uid/social') as Map;
      if (!mounted) return;
      setState(() {
        wealth = LevelInfo.fromJson(lv['wealth'] as Map);
        charm = LevelInfo.fromJson(lv['charm'] as Map);
        follows = (so['iFollow'] ?? false) as bool;
        _storeEffects = StoreEffect.decode(so['effects']);
      });
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() f, {String? done, bool close = false}) async {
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
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: plex(11.5, color: C.muted)),
          const SizedBox(width: 6),
          Text('$n', style: plex(12, w: FontWeight.w600, color: C.amber)),
        ]),
      );

  Widget _action(String label, VoidCallback onTap, {bool danger = false}) => GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(14)),
          child: Text(label, style: plex(14, w: FontWeight.w500, color: danger ? C.red : C.cream)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final card = _storeEffects.where((e) => e.kind == 'card').firstOrNull?.url;
    final vip=VipStyles.peek(uid);
    final skin=card==null && vip!=null && vip.has('profile_effect');
    final vipKick=role=='member' && widget.myRole=='member' && widget.me!=uid &&
      (VipStyles.peek(widget.me)?.has('kick_users') ?? false);
    final immune=!isOwner && (vip?.has('kick_immunity')??false);
    final badges = _storeEffects.where((e) => e.kind == 'ring' || e.kind == 'title');
    final content = Container(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(color: card == null && !skin ? C.surface : null, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (skin) VipPortrait(vip,uid,name)
        else Padding(padding:EdgeInsets.symmetric(vertical:widget.seat.frame!=null || vip?.frameUrl!=null ? 21 : 0),
          child:Avatar(name: name, key2: uid, size: 64, frame: widget.seat.frame,frameUrl:vip?.frameUrl)),
        const SizedBox(height: 12),
        VipName(name,vip,kufi(18)),
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final effect in badges) StoreEffectBadge(effect: effect),
          ]),
        ],
        if (role != 'member') ...[
          const SizedBox(height: 4),
          Text(role == 'owner' ? 'المضيف' : 'مشرف', style: plex(11.5, color: C.amber)),
        ],
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _lvl('الثروة', wealth?.level ?? 1),
          const SizedBox(width: 8),
          _lvl('الجاذبية', charm?.level ?? 1),
        ]),
        const SizedBox(height: 16),
        if (follows != null)
          _action(follows! ? 'إلغاء المتابعة' : 'متابعة', () => _run(() async {
                if (follows!) {
                  await Api.i.delete('/follows/$uid');
                } else {
                  await Api.i.put('/follows/$uid');
                }
                if (mounted) setState(() => follows = !follows!);
              })),
        if (canModerate) ...[
          const SizedBox(height: 8),
          _action('كتم الميكروفون', () => _run(() async {
                await Api.i.post('/rooms/${widget.roomId}/members/$uid/mute');
              }, done: 'تم الكتم', close: true)),
          if (isOwner) ...[
            const SizedBox(height: 8),
            _action(role == 'moderator' ? 'إزالة الإشراف' : 'تعيين مشرفاً', () => _run(() async {
                  if (role == 'moderator') {
                    await Api.i.delete('/rooms/${widget.roomId}/moderators/$uid');
                  } else {
                    await Api.i.put('/rooms/${widget.roomId}/moderators/$uid');
                  }
                }, done: 'تم التحديث', close: true)),
          ],
        ],
        if (canModerate && !immune && (isOwner || vip?.has('ban_protection')!=true)) ...[
          const SizedBox(height:8),
          _action('حظر من الغرفة',() async {
            final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
              title:Text('حظر $name من الغرفة؟'),
              actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('تراجع')),
                TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حظر'))]));
            if(ok!=true || !mounted) return;
            await _run(() async {
              await Api.i.post('/rooms/${widget.roomId}/members/$uid/kick',body:{'ban':true});
            },done:'تم الحظر',close:true);
          },danger:true),
        ],
        if ((canModerate || vipKick) && !immune) ...[
          const SizedBox(height: 8),
          _action('طرد من الغرفة', () => _run(() async {
                await Api.i.post('/rooms/${widget.roomId}/members/$uid/kick', body: {'ban': false});
              }, done: 'تم الطرد', close: true), danger: true),
        ],
      ]),
    );
    if (card == null && !skin) return SingleChildScrollView(child:content);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: ColoredBox(
        color: C.surface,
        child: SingleChildScrollView(child:Stack(children: [
          Positioned.fill(child: skin ? VipBackdrop(vip,card:true) : StoreCardBackdrop(url: card!)),
          content,
        ])),
      ),
    );
  }
}
