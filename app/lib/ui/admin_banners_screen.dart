import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/colors.dart';
import '../core/models.dart';
import 'advertisement_screen.dart';
import 'advertisement_web.dart';
import 'widgets.dart';

class AdminBannersScreen extends StatefulWidget {
  const AdminBannersScreen({super.key});

  @override
  State<AdminBannersScreen> createState() => _AdminBannersScreenState();
}

class _AdminBannersScreenState extends State<AdminBannersScreen> {
  List<Map>? _banners;
  String _assetBase = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await Api.i.get('/admin/banners') as Map;
      if (!mounted) return;
      setState(() {
        _banners = (data['banners'] as List).cast<Map>();
        _assetBase = data['assetsBaseUrl'] as String? ?? '';
        _error = null;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _edit([Map? data]) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => _BannerEditor(initial: data, assetBase: _assetBase),
        ));
    if (saved == true && mounted) await _load();
  }

  String _status(Map data) {
    if (data['active'] != true) return 'مخفي';
    final now = DateTime.now();
    final start = _readDate(data['startsAt']);
    final end = _readDate(data['endsAt']);
    if (end != null && !end.isAfter(now)) return 'منتهي';
    if (start != null && start.isAfter(now)) return 'مجدول';
    return 'منشور';
  }

  @override
  Widget build(BuildContext context) {
    final items = _banners;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('إدارة الإعلانات', style: kufi(18)),
          actions: [
            IconButton(
              tooltip: 'إضافة إعلان',
              onPressed: () => _edit(),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        body: _error != null
            ? ErrorBox(message: _error!, onRetry: _load)
            : items == null
                ? const Loading()
                : items.isEmpty
                    ? Center(child: Text('لا توجد إعلانات', style: plex(15)))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (_, index) =>
                              const Divider(height: 1),
                          itemBuilder: (_, index) {
                            final data = items[index];
                            final banner = PromoBanner.fromJson(data);
                            return ListTile(
                              leading: const Icon(Icons.campaign_outlined),
                              title: Text(banner.title,
                                  style: plex(16, w: FontWeight.w700)),
                              subtitle: Text(
                                  '${_status(data)} · الترتيب ${data['sortOrder']}',
                                  style: plex(13, color: C.muted)),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _edit(data),
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}

DateTime? _readDate(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

class _BannerEditor extends StatefulWidget {
  const _BannerEditor({required this.initial, required this.assetBase});

  final Map? initial;
  final String assetBase;

  @override
  State<_BannerEditor> createState() => _BannerEditorState();
}

class _BannerEditorState extends State<_BannerEditor> {
  final _form = GlobalKey<FormState>();
  final _creationKey = Api.newKey();
  late final _title = _controller('title');
  late final _subtitle = _controller('subtitle');
  late final _image = _controller('imagePath');
  late final _pageTitle = _controller('pageTitle');
  late final _body = _controller('pageBody');
  late final _pageImage = _controller('pageImagePath');
  late final _target = _controller('targetUrl');
  late bool _external = _target.text.isNotEmpty;
  late final _sort = _controller('sortOrder', '0');
  late String _art = widget.initial?['art'] as String? ?? 'events';
  late bool _active = widget.initial?['active'] as bool? ?? false;
  late DateTime? _start = _readDate(widget.initial?['startsAt']);
  late DateTime? _end = _readDate(widget.initial?['endsAt']);
  bool _saving = false;

  TextEditingController _controller(String key, [String fallback = '']) =>
      TextEditingController(text: widget.initial?[key]?.toString() ?? fallback);

  @override
  void dispose() {
    for (final controller in [
      _title,
      _subtitle,
      _image,
      _pageTitle,
      _body,
      _pageImage,
      _target,
      _sort,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, Object?> _values() => {
        'title': _title.text.trim(),
        'subtitle': _subtitle.text.trim(),
        'imagePath': _image.text.trim(),
        'pageTitle': _pageTitle.text.trim(),
        'pageBody': _body.text.trim(),
        'pageImagePath': _pageImage.text.trim(),
        'targetUrl': _external ? _target.text.trim() : null,
        'art': _art,
        'active': _active,
        'sortOrder': int.tryParse(_sort.text.trim()),
        'startsAt': _start?.toUtc().toIso8601String(),
        'endsAt': _end?.toUtc().toIso8601String(),
      };

  bool _validate() {
    if (!_form.currentState!.validate()) return false;
    if (!_external &&
        _body.text.trim().isEmpty &&
        _pageImage.text.trim().isEmpty) {
      toast(context, 'أضف نصًا أو صورة لصفحة الإعلان');
      return false;
    }
    final start = _start, end = _end;
    if (start != null && end != null && !end.isAfter(start)) {
      toast(context, 'موعد الانتهاء يجب أن يأتي بعد موعد البدء');
      return false;
    }
    return true;
  }

  String? _previewUrl(String input) {
    final value = input.trim();
    if (value.isEmpty) return null;
    if (value.startsWith('https://')) return value;
    if (widget.assetBase.isEmpty) return null;
    return '${widget.assetBase.replaceFirst(RegExp(r'/+$'), '')}/$value';
  }

  void _preview() {
    if (_external) {
      final address = advertisementHttpsUri(_target.text);
      if (address == null) {
        toast(context, 'أضف رابط HTTPS صالح لصفحة الإعلان');
      } else {
        openAdvertisementWeb(context, address);
      }
      return;
    }
    if (!_validate()) return;
    final banner = PromoBanner.fromJson({
      'id': widget.initial?['id'] ?? 0,
      ..._values(),
      'imageUrl': _previewUrl(_image.text),
      'pageImageUrl': _previewUrl(_pageImage.text),
    });
    Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AdvertisementScreen(banner: banner, preview: true),
        ));
  }

  Future<void> _save() async {
    if (_saving || !_validate()) return;
    setState(() => _saving = true);
    try {
      final id = widget.initial?['id'];
      if (id == null) {
        await Api.i
            .post('/admin/banners', body: _values(), idemKey: _creationKey);
      } else {
        await Api.i.put('/admin/banners/$id', body: _values());
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(
          context,
          switch (error.code) {
            'invalid_banner_image' =>
              'استخدم مسار صورة مستضافة أو رابط HTTPS صالح',
            'invalid_banner_target' => 'أضف رابط HTTPS صالح لصفحة الإعلان',
            'invalid_banner_dates' => 'تحقق من موعد بدء الإعلان وانتهائه',
            _ => error.message,
          });
    }
  }

  Future<void> _pickDate(bool start) async {
    final current = (start ? _start : _end) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2199),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null || !mounted) return;
    final value =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (start) {
        _start = value;
      } else {
        _end = value;
      }
    });
  }

  Widget _dateField(String title, DateTime? value, bool start) {
    final local = MaterialLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: plex(14)),
      subtitle: Text(value == null
          ? 'بدون تحديد'
          : '${local.formatShortDate(value)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(value))}'),
      onTap: _saving ? null : () => _pickDate(start),
      trailing: value == null
          ? const Icon(Icons.schedule_rounded)
          : IconButton(
              tooltip: 'مسح الموعد',
              onPressed: _saving
                  ? null
                  : () => setState(() {
                        if (start) {
                          _start = null;
                        } else {
                          _end = null;
                        }
                      }),
              icon: const Icon(Icons.clear_rounded),
            ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int max, {
    bool required = false,
    int lines = 1,
    bool image = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_saving,
        maxLength: max,
        minLines: lines,
        maxLines: lines,
        style: plex(15),
        textDirection: image ? TextDirection.ltr : null,
        keyboardType: image
            ? TextInputType.url
            : (lines > 1 ? TextInputType.multiline : TextInputType.text),
        decoration: InputDecoration(
          labelText: label,
          counterText: '',
          hintText: image ? 'رابط HTTPS أو مسار في استضافة الأصول' : null,
          hintStyle: plex(12, color: C.muted),
        ),
        validator: required
            ? (value) =>
                (value?.trim().isEmpty ?? true) ? 'هذا الحقل مطلوب' : null
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
            title: Text(widget.initial == null ? 'إعلان جديد' : 'تعديل الإعلان',
                style: kufi(17))),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text('البانر في الرئيسية', style: kufi(15)),
              _field(_title, 'عنوان البانر', 80, required: true),
              _field(_subtitle, 'النص المختصر', 120),
              _field(_image, 'صورة البانر', 400, image: true),
              DropdownButtonFormField<String>(
                value: _art,
                decoration: const InputDecoration(labelText: 'الصورة البديلة'),
                items: const [
                  DropdownMenuItem(value: 'games', child: Text('الألعاب')),
                  DropdownMenuItem(value: 'leaders', child: Text('المتصدرون')),
                  DropdownMenuItem(value: 'events', child: Text('الفعاليات')),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _art = value);
                      },
              ),
              const SizedBox(height: 24),
              Text('وجهة البانر', style: kufi(15)),
              DropdownButtonFormField<bool>(
                value: _external,
                decoration: const InputDecoration(labelText: 'نوع صفحة الويب'),
                items: const [
                  DropdownMenuItem(
                      value: true, child: Text('رابط صفحة ويب جاهزة')),
                  DropdownMenuItem(
                      value: false, child: Text('صفحة ينشرها الخادم')),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _external = value);
                      },
              ),
              const SizedBox(height: 12),
              if (_external)
                TextFormField(
                  controller: _target,
                  enabled: !_saving,
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'رابط صفحة الإعلان',
                    hintText: 'https://',
                    counterText: '',
                  ),
                  validator: (value) => advertisementHttpsUri(value) == null
                      ? 'أدخل رابط HTTPS صالحًا'
                      : null,
                )
              else ...[
                _field(_pageTitle, 'عنوان الصفحة', 80, required: true),
                _field(_body, 'محتوى الإعلان', 6000, lines: 5),
                _field(_pageImage, 'صورة داخل الصفحة', 400, image: true),
                if (hostedAdvertisementUri(
                        (widget.initial?['id'] as num?)?.toInt() ?? 0)
                    case final address?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('نسخ رابط الصفحة'),
                    subtitle: const Text('الرابط يعمل بعد نشر الإعلان'),
                    trailing: const Icon(Icons.copy_rounded),
                    onTap: () async {
                      await Clipboard.setData(
                          ClipboardData(text: address.toString()));
                      if (context.mounted) toast(context, 'تم نسخ الرابط');
                    },
                  ),
              ],
              const SizedBox(height: 12),
              Text('النشر', style: kufi(15)),
              TextFormField(
                controller: _sort,
                enabled: !_saving,
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true),
                decoration: const InputDecoration(labelText: 'ترتيب العرض'),
                validator: (value) {
                  final number = int.tryParse(value?.trim() ?? '');
                  return number == null || number.abs() > 10000
                      ? 'الترتيب غير صالح'
                      : null;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('نشر الإعلان', style: plex(15)),
                value: _active,
                onChanged:
                    _saving ? null : (value) => setState(() => _active = value),
              ),
              _dateField('بدء الظهور', _start, true),
              _dateField('انتهاء الظهور', _end, false),
              const SizedBox(height: 12),
              OutlinedButton(
                  onPressed: _saving ? null : _preview,
                  child: Text(
                      _external ? 'معاينة الصفحة داخل التطبيق' : 'معاينة المحتوى',
                      style: plex(15))),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text('حفظ الإعلان', style: plex(15, w: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
