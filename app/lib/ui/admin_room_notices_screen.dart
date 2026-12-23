import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import 'widgets.dart';

String _noticeError(ApiException e) => switch (e.code) {
      'invalid_notice_asset' =>
        'أضف ملف SVGA 2.0 صالحًا أو رابط HTTPS لملف SVGA',
      'invalid_notice_win' => 'تحقق من الحد الأدنى للربح',
      'gift_not_found' => 'اختر هدية متاحة',
      'invalid_notice_rule' => 'تحقق من اسم الإعلان وأولويته',
      _ => e.message,
    };

class AdminRoomNoticesScreen extends StatefulWidget {
  const AdminRoomNoticesScreen({super.key});

  @override
  State<AdminRoomNoticesScreen> createState() => _AdminRoomNoticesScreenState();
}

class _AdminRoomNoticesScreenState extends State<AdminRoomNoticesScreen> {
  List<Map>? _rules;
  List<Map> _gifts = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await Api.i.get('/admin/room-notices') as Map;
      if (!mounted) return;
      setState(() {
        _rules = (result['rules'] as List).cast<Map>();
        _gifts = (result['gifts'] as List).cast<Map>();
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _noticeError(e));
    }
  }

  Future<void> _edit([Map? rule]) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => _NoticeRuleEditor(rule: rule, gifts: _gifts),
        ));
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rules = _rules;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('إشعارات الغرف', style: kufi(17)),
          actions: [
            IconButton(
              tooltip: 'إضافة إعلان',
              onPressed: rules == null ? null : () => _edit(),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        body: _error != null
            ? ErrorBox(message: _error!, onRetry: _load)
            : rules == null
                ? const Loading()
                : rules.isEmpty
                    ? Center(
                        child: Text('لا توجد إعلانات بعد', style: plex(15)))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: rules.length,
                          separatorBuilder: (_, index) =>
                              const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final rule = rules[index];
                            final win = rule['kind'] == 'win';
                            final trigger = win
                                ? 'ربح ${groupedNumber(rule['minWin'] as int)} كوينز أو أكثر'
                                : 'هدية ${rule['giftName']}';
                            return ListTile(
                              leading: Icon(win
                                  ? Icons.monetization_on_outlined
                                  : Icons.card_giftcard_rounded),
                              title: Text(rule['name'] as String,
                                  style: plex(15, w: FontWeight.w700)),
                              subtitle: Text(
                                '$trigger · ${rule['active'] == true ? 'مفعّل' : 'متوقف'}',
                                style: plex(13, color: C.muted),
                              ),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _edit(rule),
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}

class _NoticeRuleEditor extends StatefulWidget {
  const _NoticeRuleEditor({required this.rule, required this.gifts});

  final Map? rule;
  final List<Map> gifts;

  @override
  State<_NoticeRuleEditor> createState() => _NoticeRuleEditorState();
}

class _NoticeRuleEditorState extends State<_NoticeRuleEditor> {
  final _form = GlobalKey<FormState>();
  final _creationKey = Api.newKey();
  late final _name = _field('name');
  late final _minimum = _field('minWin', '10000');
  late final _asset = _field('assetPath');
  late final _priority = _field('priority', '0');
  late String _kind = widget.rule?['kind'] as String? ?? 'gift';
  late String? _giftId = widget.rule?['giftId'] as String?;
  late bool _active = widget.rule?['active'] as bool? ?? true;
  bool _saving = false, _uploading = false;

  TextEditingController _field(String key, [String fallback = '']) =>
      TextEditingController(text: widget.rule?[key]?.toString() ?? fallback);

  @override
  void dispose() {
    for (final field in [_name, _minimum, _asset, _priority]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _upload() async {
    setState(() => _uploading = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['svga'],
      );
      final file = result?.files.single;
      if (file == null || !mounted) return;
      if (file.size > 4000000 || file.path == null) {
        toast(context, 'اختر ملف SVGA بحجم لا يتجاوز 4 ميغابايت');
        return;
      }
      final response = await Api.i.postBytes(
        '/admin/room-notices/upload',
        await File(file.path!).readAsBytes(),
        contentType: 'application/octet-stream',
      ) as Map;
      if (mounted) _asset.text = response['assetPath'] as String;
    } on ApiException catch (e) {
      if (mounted) toast(context, _noticeError(e));
    } on FileSystemException {
      if (mounted) toast(context, 'تعذّرت قراءة ملف الحركة');
    } on PlatformException {
      if (mounted) toast(context, 'تعذّر فتح منتقي الملفات');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _uploading || !_form.currentState!.validate()) return;
    final body = {
      'name': _name.text.trim(),
      'kind': _kind,
      'giftId': _kind == 'gift' ? _giftId : null,
      'minWin': _kind == 'win' ? int.parse(_minimum.text.trim()) : null,
      'assetPath': _asset.text.trim(),
      'priority': int.parse(_priority.text.trim()),
      'active': _active,
    };
    setState(() => _saving = true);
    try {
      final id = widget.rule?['id'];
      if (id == null) {
        await Api.i.post('/admin/room-notices/rules',
            body: body, idemKey: _creationKey);
      } else {
        await Api.i.put('/admin/room-notices/rules/$id', body: body);
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, _noticeError(e));
    }
  }

  String? _number(String? value, int min, int max) {
    final number = int.tryParse(value?.trim() ?? '');
    return number == null || number < min || number > max
        ? 'القيمة غير صالحة'
        : null;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
            title: Text(widget.rule == null ? 'إضافة إعلان' : 'تعديل الإعلان',
                style: kufi(17))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(
              controller: _name,
              maxLength: 80,
              decoration:
                  const InputDecoration(labelText: 'اسم الإعلان في الإدارة'),
              validator: (text) =>
                  (text?.trim().isEmpty ?? true) ? 'اكتب اسم الإعلان' : null,
            ),
            DropdownButtonFormField<String>(
              value: _kind,
              decoration: const InputDecoration(labelText: 'يظهر الإعلان عند'),
              items: const [
                DropdownMenuItem(
                    value: 'gift', child: Text('إرسال هدية محددة')),
                DropdownMenuItem(value: 'win', child: Text('ربح كوينزات')),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _kind = value);
                    },
            ),
            if (_kind == 'gift')
              DropdownButtonFormField<String>(
                isExpanded: true,
                menuMaxHeight: 340,
                value: _giftId,
                decoration: const InputDecoration(labelText: 'الهدية'),
                items: [
                  for (final gift in widget.gifts)
                    DropdownMenuItem(
                        value: gift['id'] as String,
                        child: Text(gift['nameAr'] as String)),
                ],
                onChanged:
                    _saving ? null : (value) => setState(() => _giftId = value),
                validator: (value) => value == null ? 'اختر الهدية' : null,
              )
            else
              TextFormField(
                controller: _minimum,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'الربح الصافي المطلوب أو أكثر',
                  helperText: 'عند تحقق أكثر من حد، يظهر إعلان الحد الأعلى.',
                ),
                validator: (value) => _number(value, 1, 100000000),
              ),
            TextFormField(
              controller: _asset,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'مسار أو رابط SVGA'),
              validator: (value) =>
                  (value?.trim().isEmpty ?? true) ? 'أضف ملف الحركة' : null,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _uploading || _saving ? null : _upload,
                icon: const Icon(Icons.upload_file_rounded),
                label: Text(_uploading ? 'جارٍ الرفع' : 'رفع SVGA'),
              ),
            ),
            TextFormField(
              controller: _priority,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: const InputDecoration(
                labelText: 'الأولوية',
                helperText:
                    'عند التعادل، يعرض التطبيق الإعلان صاحب الرقم الأصغر.',
              ),
              validator: (value) => _number(value, -1000, 1000),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('تفعيل الإعلان'),
              value: _active,
              onChanged:
                  _saving ? null : (value) => setState(() => _active = value),
            ),
            FilledButton(
              onPressed: _saving || _uploading ? null : _save,
              child: Text(_saving ? 'جارٍ الحفظ' : 'حفظ الإعلان'),
            ),
          ]),
        ),
      ),
    );
  }
}
