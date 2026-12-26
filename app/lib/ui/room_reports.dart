import 'package:flutter/material.dart';

import '../core/api.dart';

const _reasons = {'harassment': 'إساءة أو مضايقة', 'spam': 'رسائل مزعجة', 'unsafe_content': 'محتوى مؤذٍ', 'other': 'سبب آخر'};

class RoomReportDialog extends StatefulWidget {
  final String roomId;
  const RoomReportDialog({super.key, required this.roomId});
  @override
  State<RoomReportDialog> createState() => _RoomReportDialogState();
}

class _RoomReportDialogState extends State<RoomReportDialog> {
  String? reason, error;
  String note = '';
  bool sending = false;

  Future<void> _submit() async {
    if (sending || reason == null) return;
    setState(() { sending = true; error = null; });
    try {
      final r = await Api.i.post('/rooms/${widget.roomId}/reports', body: {'reason': reason, 'note': note.trim()}) as Map;
      if (mounted) Navigator.pop(context, r['existing'] == true ? 'لديك بلاغ مفتوح عن هذه الغرفة' : 'وصل بلاغك إلى فريق المراجعة');
    } on ApiException catch (e) {
      if (mounted) setState(() { sending = false; error = e.code == 'report_limit' ? 'بلغت الحد اليومي للبلاغات' : e.message; });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('إبلاغ عن الغرفة'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String>(value: reason, isExpanded: true,
        decoration: const InputDecoration(labelText: 'سبب البلاغ'),
        items: [for (final e in _reasons.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: sending ? null : (v) => setState(() => reason = v)),
      TextField(enabled: !sending, maxLength: 400, minLines: 2, maxLines: 4,
        decoration: const InputDecoration(labelText: 'تفاصيل اختيارية'), onChanged: (v) => note = v),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ])),
    actions: [
      TextButton(onPressed: sending ? null : () => Navigator.pop(context), child: const Text('إلغاء')),
      FilledButton(onPressed: sending || reason == null ? null : _submit, child: Text(sending ? 'جارٍ الإرسال' : 'إرسال البلاغ')),
    ],
  );
}
