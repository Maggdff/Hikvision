import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/colors.dart';
import '../core/profiles.dart';
import '../room/voice.dart';
import 'private_call.dart';
import 'game_screen.dart';
import 'visible_polling.dart';
import 'widgets.dart';

const _types = {'call': 'مكالمة صوتية', 'guardian': 'حارس', 'bond': 'رفيق'};
const _icons = {
  'challenge': Icons.sports_esports_rounded,
  'call': Icons.call_rounded,
  'guardian': Icons.shield_outlined,
  'bond': Icons.handshake_outlined
};

Future<void> _openCall(BuildContext context, Map row) async {
  if (VoiceSession.inRoom) {
    toast(context, 'غادر الغرفة الصوتية أولًا');
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PrivateCall(
          id: row['id'] as String,
          peer: row['peerUid'] as String,
          accepted: row['status'] == 'active')));
}

class ConnectionMenu extends StatefulWidget {
  final String peer;
  final VoidCallback? onChange;
  const ConnectionMenu(this.peer, {super.key, this.onChange});
  @override
  State<ConnectionMenu> createState() => _ConnectionMenuState();
}

class _ConnectionMenuState extends State<ConnectionMenu> {
  bool busy = false;
  Future<void> _request(String kind) async {
    if (busy) return;
    if (kind == 'call' && VoiceSession.inRoom) {
      toast(context, 'غادر الغرفة الصوتية أولًا');
      return;
    }
    setState(() => busy = true);
    try {
      if (kind == 'challenge') {
        final game = await showModalBottomSheet<String>(
            context: context,
            builder: (ctx) => SafeArea(
                    child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(16),
                        children: [
                      Text('تحدٍّ خاص بينكما', style: kufi(17)),
                      Text(
                          'أمام صديقك دقيقتان لقبول الدعوة. النتيجة خارج الترتيب العام.',
                          style: plex(13)),
                      for (final k in ['orbit', 'chess', 'domino'])
                        ListTile(
                            title: Text(gameKindNames[k]!, style: plex(16)),
                            leading: const Icon(Icons.sports_esports_rounded),
                            onTap: () => Navigator.pop(ctx, k))
                    ])));
        if (!mounted || game == null) return;
        final invitation = await Api.i.post('/games/challenge',
            body: {'peerUid': widget.peer, 'kind': game}) as Map;
        if (!mounted) return;
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    GameScreen(initialGameId: invitation['id'] as String)));
        if (mounted) widget.onChange?.call();
        return;
      }
      final row = await Api.i.post('/me/connections',
          body: {'kind': kind, 'peerUid': widget.peer}) as Map;
      if (!mounted) return;
      if (kind == 'call') {
        await _openCall(context, row);
      } else {
        toast(
            context,
            row['status'] == 'active'
                ? 'العلاقة قائمة بالفعل'
                : 'الطلب بانتظار موافقة صديقك');
      }
      if (mounted) widget.onChange?.call();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
      enabled: !busy,
      tooltip: 'اتصال وعلاقات',
      onSelected: _request,
      icon: busy
          ? const SizedBox.square(
              dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.add_call),
      itemBuilder: (_) => [
            const PopupMenuItem(
                value: 'challenge',
                child: Row(children: [
                  Icon(Icons.sports_esports_rounded),
                  SizedBox(width: 12),
                  Text('تحدٍّ خاص')
                ])),
            for (final kind in _types.keys)
              PopupMenuItem(
                  value: kind,
                  child: Row(children: [
                    Icon(_icons[kind]),
                    const SizedBox(width: 12),
                    Text(kind == 'call'
                        ? 'اتصال صوتي'
                        : kind == 'guardian'
                            ? 'طلب أن أكون حارسًا'
                            : 'طلب رفقة')
                  ]))
          ]);
}

class ConnectionsScreen extends StatelessWidget {
  const ConnectionsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Y.bg,
      appBar: AppBar(
          title: Text('العلاقات والمكالمات', style: kufi(18, color: Y.ink)),
          backgroundColor: Y.card,
          iconTheme: const IconThemeData(color: Y.ink)),
      body: const SafeArea(child: ConnectionList()));
}

/// Compact mode is mounted on the shell and the conversation, and pauses on route changes.
class ConnectionList extends StatefulWidget {
  final bool compact;
  final String? peer;
  const ConnectionList({super.key, this.compact = false, this.peer});
  @override
  State<ConnectionList> createState() => _ConnectionListState();
}

class _ConnectionListState extends State<ConnectionList>
    with WidgetsBindingObserver, VisiblePolling<ConnectionList> {
  List<Map>? rows;
  bool busy = false;
  String? error;
  int sequence = 0;
  @override
  Duration get refreshInterval => Duration(seconds: widget.compact ? 6 : 9);
  @override
  Future<void> refreshVisible() async {
    if (busy) return;
    final generation = ++sequence;
    try {
      final r = await Api.i.get('/me/connections') as Map;
      if (!mounted || generation != sequence) return;
      final next = (r['items'] as List)
          .cast<Map>()
          .where((x) => widget.peer == null || x['peerUid'] == widget.peer)
          .toList();
      setState(() {
        rows = next;
        error = null;
      });
      final peers = next
          .take(widget.compact ? 1 : 20)
          .map((x) => x['peerUid'] as String)
          .toSet();
      await Future.wait(peers.map(Profiles.get));
      if (mounted && generation == sequence) setState(() {});
    } on ApiException catch (e) {
      if (mounted && generation == sequence) setState(() => error = e.message);
    }
  }

  Future<void> _act(Map row, bool yes) async {
    if (busy) return;
    if (yes && row['kind'] == 'call' && VoiceSession.inRoom) {
      toast(context, 'غادر الغرفة الصوتية أولًا');
      return;
    }
    sequence++;
    setState(() => busy = true);
    final path = '/me/connections/${row['id']}';
    try {
      if (row['kind'] == 'challenge') {
        final gamePath = '/games/${row['id']}';
        if (!yes) {
          await Api.i.post('$gamePath/cancel');
        } else {
          if (row['status'] == 'pending' && row['incoming'] == true) {
            await Api.i.post('$gamePath/join');
          }
          if (mounted) {
            await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        GameScreen(initialGameId: row['id'] as String)));
          }
        }
      } else if (!yes) {
        await Api.i.delete(path);
      } else {
        final item = row['status'] == 'active' || row['incoming'] != true
            ? row
            : await Api.i.post('$path/accept') as Map;
        if (mounted && item['kind'] == 'call') await _openCall(context, item);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await refreshVisible();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = rows ?? const <Map>[];
    if (widget.compact) {
      final live = list.where((x) =>
          x['kind'] == 'call' ||
          x['kind'] == 'challenge' ||
          (x['status'] == 'pending' && x['incoming'] == true));
      if (live.isEmpty || error != null) return const SizedBox.shrink();
      return SafeArea(
          bottom: false,
          top: widget.peer == null,
          child: ConnectionRow(
              row: live.first,
              disabled: busy,
              onAction: (yes) => _act(live.first, yes)));
    }
    if (error != null) {
      return ErrorBox(message: error!, onRetry: refreshVisible);
    }
    if (rows == null) return const Loading();
    return RefreshIndicator(
        onRefresh: refreshVisible,
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              Text(
                  'ابدأ من محادثة مع صديق تتابعه ويتابعك. تستمر الرفقة والحراسة بموافقة الطرفين وتنتهيان بالحظر أو إلغاء المتابعة. الحراسة علاقة اجتماعية ولا تمنح صلاحيات الإشراف.',
                  style: plex(14, color: Y.sub, height: 1.6)),
              const SizedBox(height: 14),
              if (list.isEmpty)
                Text('لا توجد علاقات أو طلبات معلّقة.',
                    style: plex(14, color: Y.ink)),
              for (final item in list)
                ConnectionRow(
                    row: item,
                    disabled: busy,
                    onAction: (yes) => _act(item, yes))
            ]));
  }
}

class ConnectionRow extends StatelessWidget {
  final Map row;
  final bool disabled;
  final ValueChanged<bool> onAction;
  const ConnectionRow(
      {super.key,
      required this.row,
      required this.disabled,
      required this.onAction});
  @override
  Widget build(BuildContext context) {
    final incoming = row['incoming'] == true;
    final active = row['status'] == 'active';
    final call = row['kind'] == 'call';
    final challenge = row['kind'] == 'challenge';
    final gameName = gameKindNames[row['gameKind']] ?? 'لعبة';
    final name = Profiles.peek(row['peerUid'] as String)?.name ?? 'صديق';
    final role = row['kind'] == 'guardian'
        ? (incoming ? 'حارسك' : 'أنت الحارس')
        : _types[row['kind']];
    final status = challenge
        ? (active
            ? 'تحدٍّ خاص · $gameName'
            : incoming
                ? 'دعوة إلى $gameName'
                : 'بانتظار الرد · $gameName')
        : active
            ? (call ? 'مكالمة جارية' : role)
            : incoming
                ? (call
                    ? 'اتصال وارد'
                    : row['kind'] == 'guardian'
                        ? 'يريد أن يكون حارسك'
                        : 'طلب رفقة')
                : 'بانتظار الرد';
    return Card(
        color: Y.card,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
            child: Row(children: [
              Icon(_icons[row['kind']], color: Y.mintDark),
              const SizedBox(width: 9),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: plex(15, color: Y.ink, w: FontWeight.w700)),
                    Text(status ?? '', style: plex(12, color: Y.sub)),
                  ])),
              if (call || challenge || incoming && !active)
                IconButton(
                    tooltip: (call || challenge) && (active || !incoming)
                        ? (challenge ? 'فتح التحدي' : 'فتح المكالمة')
                        : 'قبول',
                    color: Y.mintDark,
                    onPressed: disabled ? null : () => onAction(true),
                    icon: Icon(challenge && (active || !incoming)
                        ? Icons.sports_esports_rounded
                        : call
                            ? Icons.call_rounded
                            : Icons.check_rounded)),
              IconButton(
                  tooltip: active
                      ? 'إنهاء'
                      : incoming
                          ? 'رفض'
                          : 'إلغاء',
                  color: C.red,
                  onPressed: disabled ? null : () => onAction(false),
                  icon: Icon(
                      call ? Icons.call_end_rounded : Icons.close_rounded)),
            ])));
  }
}
