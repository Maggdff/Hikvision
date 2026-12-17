import 'package:flutter/material.dart';

import '../core/api.dart';
import 'widgets.dart';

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

class RoomReportQueue extends StatefulWidget {
  const RoomReportQueue({super.key});
  @override
  State<RoomReportQueue> createState() => _RoomReportQueueState();
}

class _RoomReportQueueState extends State<RoomReportQueue> {
  List<Map>? reports;
  String? error;
  final busy = <String>{};
  int revision = 0;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final request = ++revision;
    try {
      final r = await Api.i.get('/admin/room-reports') as Map;
      if (mounted && request == revision) setState(() { reports = (r['reports'] as List).cast<Map>(); error = null; });
    } on ApiException catch (e) {
      if (mounted && request == revision) setState(() => error = e.message);
    }
  }

  Future<void> _decide(String id, String status) async {
    if (busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      await Api.i.put('/admin/room-reports/$id', body: {'status': status});
      await _load();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.code == 'report_decided' ? 'عالج مشرف آخر هذا البلاغ' : e.message);
      if (e.code == 'report_decided') await _load();
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الغرف'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث البلاغات'),
    ]),
    body: error != null ? ErrorBox(message: error!, onRetry: _load)
      : reports == null ? const Loading()
      : reports!.isEmpty ? const Center(child: Text('لا توجد بلاغات مفتوحة'))
      : ListView.builder(padding: const EdgeInsets.all(12), itemCount: reports!.length, itemBuilder: (_, i) {
          final r = reports![i];
          final id = r['id'] as String;
          final time = DateTime.parse(r['createdAt'] as String).toLocal();
          final local = MaterialLocalizations.of(context);
          return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['title'] as String, style: Theme.of(context).textTheme.titleMedium),
              SelectableText('معرّف الغرفة ${r['roomId']}'),
              Text('${_reasons[r['reason']]} · ${local.formatShortDate(time)} ${local.formatTimeOfDay(TimeOfDay.fromDateTime(time))}'),
              if ((r['note'] as String).isNotEmpty) SelectableText(r['note'] as String),
              Wrap(spacing: 8, children: [
                TextButton(onPressed: busy.contains(id) ? null : () => _decide(id, 'reviewed'), child: const Text('تمت المراجعة')),
                TextButton(onPressed: busy.contains(id) ? null : () => _decide(id, 'dismissed'), child: const Text('حفظ دون إجراء')),
              ]),
            ],
          )));
        }),
  );
}
