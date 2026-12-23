import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/colors.dart';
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

class RoomNoticeBanner extends StatelessWidget {
  const RoomNoticeBanner({super.key, required this.notice, this.onTap});

  final RoomNotice notice;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final status = notice.roomStatus == 'closed'
        ? ' · أُغلقت الغرفة'
        : notice.privateRoom
            ? ' · خاصة'
            : notice.entryLocked
                ? ' · الدخول مقيّد'
                : '';
    final coins = notice.kind == 'win';
    final sender = Profiles.peek(notice.uid)?.name ?? 'عضو';
    final receiver = Profiles.peek(notice.recipientUid ?? '')?.name;
    final headline = coins
        ? '$sender ربح ${groupedNumber(notice.amount)} كوينز'
        : '$sender أرسل ${notice.giftName ?? 'هدية'}${receiver == null ? '' : ' إلى $receiver'}';
    final tint = coins ? const Color(0xFF533816) : const Color(0xFF502135);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: tint,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 62,
            child: Stack(fit: StackFit.expand, children: [
              if (!reduceMotion)
                if (notice.assetUrl case final url?)
                  IgnorePointer(child: SvgaView(url: url, fit: BoxFit.contain)),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: C.amber.withValues(alpha: .7)),
                  gradient: LinearGradient(colors: [
                    Colors.black.withValues(alpha: .65),
                    Colors.black.withValues(alpha: .32),
                    Colors.black.withValues(alpha: .5),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Icon(
                      coins
                          ? Icons.monetization_on_rounded
                          : Icons.card_giftcard_rounded,
                      color: C.amber,
                      size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: plex(13,
                              w: FontWeight.w700, color: Colors.white)),
                      Text(notice.roomTitle + status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: plex(11, color: const Color(0xFFFFE1A5))),
                    ],
                  )),
                  if (onTap != null)
                    const Icon(Icons.chevron_left_rounded,
                        color: C.amber, size: 22),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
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
