import { modal } from './tools.js';

function node(tag, text) {
  const element = document.createElement(tag);
  if (text != null) element.textContent = text;
  return element;
}

function fields(row) {
  const labels = [];
  const controls = {};
  function add(key, title, type = 'text', options = {}) {
    const label = node('label', title);
    const input = node(['select', 'textarea'].includes(type) ? type : 'input');
    if (input.tagName === 'INPUT') input.type = type;
    input.name = key;
    if (type === 'select') {
      for (const [value, text] of options.items) input.add(new Option(text, value));
    }
    Object.assign(input, options.attrs || {});
    let value = row[key] ?? options.initial ?? '';
    if (type === 'datetime-local' && value) {
      const date = new Date(value);
      value = new Date(date.getTime() - date.getTimezoneOffset() * 60000).toISOString().slice(0, 23);
    }
    if (type === 'checkbox') input.checked = row[key] ?? true;
    else if (type !== 'file') input.value = value;
    label.append(input);
    labels.push(label);
    controls[key] = input;
    return input;
  }
  function values() {
    const body = {};
    for (const [key, input] of Object.entries(controls)) {
      if (input.disabled || input.type === 'file') continue;
      if (input.type === 'number') body[key] = input.valueAsNumber;
      else if (input.type === 'checkbox') body[key] = input.checked;
      else if (input.type === 'datetime-local') body[key] = input.value ? new Date(input.value).toISOString() : null;
      else body[key] = input.value.trim();
    }
    return body;
  }
  return { labels, add, values };
}

function toggle(input, visible) {
  input.parentElement.hidden = input.disabled = !visible;
}

function secureUrl(value, base) {
  const url = new URL(value, base ? base.replace(/\/?$/, '/') : undefined);
  if (url.protocol !== 'https:' || url.username || url.password) throw Error('أدخل رابط HTTPS صالحًا');
  return url.href;
}

function bannerEditor(api, row, data) {
  const { labels, add, values } = fields(row);
  const key = crypto.randomUUID();
  const title = add('title', 'عنوان الإعلان', 'text', { attrs: { required: true, maxLength: 80 } });
  add('subtitle', 'العنوان الفرعي', 'text', { attrs: { maxLength: 120 } });
  add('art', 'التصميم', 'select', {
    initial: 'events', items: [['events', 'الفعاليات'], ['leaders', 'المتصدرون'], ['games', 'الألعاب']],
  });
  add('imagePath', 'صورة الإعلان · مسار أو رابط HTTPS');
  const destination = add('destination', 'عند الضغط على الإعلان', 'select', {
    initial: row.targetUrl ? 'link' : 'page', items: [['page', 'صفحة داخلية'], ['link', 'رابط خارجي']],
  });
  const target = add('targetUrl', 'الرابط الخارجي', 'url', { attrs: { required: true, dir: 'ltr' } });
  const pageTitle = add('pageTitle', 'عنوان الصفحة', 'text', { attrs: { required: true, maxLength: 80 } });
  const pageBody = add('pageBody', 'محتوى الصفحة', 'textarea', { attrs: { rows: 5, maxLength: 6000 } });
  const pageImage = add('pageImagePath', 'صورة الصفحة · مسار أو رابط HTTPS');
  destination.onchange = () => {
    const internal = destination.value === 'page';
    toggle(target, !internal);
    for (const input of [pageTitle, pageBody, pageImage]) toggle(input, internal);
  };
  destination.onchange();
  const preview = node('details');
  const sample = node('div');
  preview.append(node('summary', 'معاينة الإعلان والوجهة'), sample);
  function render() {
    const body = values();
    sample.replaceChildren(node('h3', title.value), node('p', body.subtitle));
    function image(path) {
      if (!path) return;
      const img = node('img');
      img.alt = 'تعذرت معاينة الصورة';
      img.referrerPolicy = 'no-referrer';
      img.src = secureUrl(path, data.assetsBaseUrl);
      sample.append(img);
    }
    try {
      image(body.imagePath);
      if (body.targetUrl) {
        const link = node('a', 'فتح الرابط في نافذة جديدة');
        link.href = secureUrl(body.targetUrl);
        link.target = '_blank';
        link.rel = 'noopener noreferrer';
        sample.append(link);
      } else {
        sample.append(node('h3', body.pageTitle), node('p', body.pageBody));
        image(body.pageImagePath);
      }
    } catch { sample.append(node('p', 'تحقق من رابط الوجهة أو مسار الصورة')); }
  }
  preview.ontoggle = () => { if (preview.open) render(); };
  for (const label of labels) label.addEventListener('change', () => { if (preview.open) render(); });
  labels.push(preview);
  add('startsAt', 'بدء العرض بالتوقيت المحلي (اختياري)', 'datetime-local', { attrs: { step: 'any' } });
  add('endsAt', 'نهاية العرض بالتوقيت المحلي (اختياري)', 'datetime-local', { attrs: { step: 'any' } });
  add('sortOrder', 'الترتيب', 'number', { initial: 0, attrs: { required: true, min: -10000, max: 10000 } });
  add('active', 'مفعّل', 'checkbox');
  modal(row.id ? 'تعديل الإعلان' : 'إعلان جديد', () => {
    const body = values();
    delete body.destination;
    if (body.startsAt && body.endsAt && body.startsAt >= body.endsAt) throw Error('النهاية يجب أن تلي البداية');
    if (destination.value === 'link') {
      body.targetUrl = secureUrl(body.targetUrl);
      body.pageTitle = pageTitle.value.trim() || body.title;
      body.pageBody = pageBody.value.trim();
      body.pageImagePath = pageImage.value.trim();
    } else if (!body.pageBody && !body.pageImagePath) throw Error('أضف نصًا أو صورة للصفحة');
    return row.id ? api('admin/banners/' + row.id, 'PUT', body) : api('admin/banners', 'POST', body, key);
  }, labels);
}

function svgaField(add, api, endpoint) {
  const path = add('assetPath', 'مسار SVGA أو رابط HTTPS', 'text', { attrs: { dir: 'ltr' } });
  const file = add('upload', 'أو ارفع ملف SVGA حتى 4 ميغابايت', 'file', { attrs: { accept: '.svga' } });
  file.onchange = () => { path.disabled = !!file.files.length; };
  return async (required) => {
    const upload = file.files[0];
    if (upload) {
      if (!/\.svga$/i.test(upload.name) || upload.size > 4000000) throw Error('اختر ملف SVGA حتى 4 ميغابايت');
      const result = await api(endpoint, 'POST', upload);
      path.value = result.assetPath;
      path.disabled = false;
      file.value = '';
    }
    const value = path.value.trim();
    if (required && !value) throw Error('اختر ملفًا أو أدخل مساره');
    if (value && !/\.svga(?:[?#]|$)/i.test(value)) throw Error('يجب أن ينتهي مسار الملف بـ .svga');
    return value || null;
  };
}

export function productEditor(api, row, data) {
  const { labels, add, values } = fields(row);
  const current = data.storeSections.find((section) => section.id === row.sectionId);
  const sections = data.storeSections.filter((section) =>
    section.kind !== 'home' && (!row.id || section.kind === current?.kind));
  const section = add('sectionId', 'قسم المنتج', 'select', {
    initial: '', attrs: { required: true },
    items: [['', 'اختر القسم'], ...sections.map((item) => [
      item.id, item.nameAr + (item.active ? '' : ' (متوقف)'),
    ])],
  });
  const hint = node('small');
  labels.push(hint);
  section.onchange = () => {
    const selected = sections.find((item) => item.id === section.value);
    hint.textContent = [
      selected?.active === false && 'القسم متوقف. سيظهر المنتج عند تفعيل القسم والمنتج.',
      selected?.kind === 'title' && 'ملف الحركة اختياري للألقاب.',
    ].filter(Boolean).join(' ');
  };
  section.onchange();
  if (!row.id) {
    add('id', 'معرّف المنتج · أحرف إنجليزية صغيرة وأرقام وشرطة سفلية', 'text', {
      initial: 'item_' + crypto.randomUUID().replaceAll('-', '').slice(0, 16),
      attrs: { dir: 'ltr', required: true, pattern: '[a-z0-9_]{2,32}', maxLength: 32 },
    });
  }
  add('nameAr', 'الاسم بالعربية', 'text', { attrs: { required: true, maxLength: 40 } });
  add('nameEn', 'الاسم بالإنجليزية', 'text', { attrs: { required: true, maxLength: 40, dir: 'ltr' } });
  add('priceCoins', 'السعر بالعملات', 'number', { attrs: { min: 1, max: 10000000, required: true } });
  const asset = svgaField(add, api, 'admin/frames/upload');
  add('minVip', 'الحد الأدنى للعضوية', 'select', {
    items: [['', 'للجميع'], ...Array.from({ length: 12 }, (_, i) => [String(i + 1), 'VIP ' + (i + 1)])],
  });
  add('sortOrder', 'ترتيب الظهور', 'number', { initial: 0, attrs: { min: -1000, max: 1000, required: true } });
  add('active', 'عرض المنتج في المتجر', 'checkbox');
  modal(row.id ? 'تعديل المنتج · ' + row.nameAr : 'إضافة منتج', async () => {
    const body = values();
    const id = row.id || body.id;
    if (!row.id && data.frames.some((item) => item.id === id)) throw Error('معرّف المنتج مستخدم');
    if (!body.nameAr || !body.nameEn) throw Error('أدخل اسم المنتج باللغتين');
    const selected = sections.find((item) => item.id === body.sectionId);
    if (!selected) throw Error('اختر قسمًا للمنتج');
    delete body.id;
    body.minVip = body.minVip ? Number(body.minVip) : null;
    body.createOnly = !row.id;
    body.assetPath = await asset(selected.kind !== 'title' && !(row.id && !row.assetPath && selected.kind === 'avatar'));
    if (body.assetPath && !body.assetPath.startsWith('https://') && !data.assetsBaseUrl) {
      throw Error('استخدم رابط HTTPS كاملًا أو ارفع الملف لأن عنوان تخزين الأصول غير مضبوط');
    }
    return api('admin/frames/' + encodeURIComponent(id), 'PUT', body);
  }, labels);
}

function noticeEditor(api, row, data) {
  const { labels, add, values } = fields(row);
  const key = crypto.randomUUID();
  add('name', 'اسم الإشعار', 'text', { attrs: { required: true, maxLength: 80 } });
  const kind = add('kind', 'سبب العرض', 'select', {
    initial: 'gift', items: [['gift', 'إرسال هدية'], ['win', 'ربح عملات']],
  });
  const gift = add('giftId', 'الهدية', 'select', {
    attrs: { required: true }, items: [['', 'اختر هدية'], ...data.gifts.map((item) =>
      [item.id, item.nameAr + (item.giftActive ? '' : ' (متوقفة)')])],
  });
  const win = add('minWin', 'الحد الأدنى للربح', 'number', {
    initial: 10000, attrs: { min: 1, max: 100000000, required: true },
  });
  kind.onchange = () => {
    toggle(gift, kind.value === 'gift');
    toggle(win, kind.value === 'win');
  };
  kind.onchange();
  const asset = svgaField(add, api, 'admin/room-notices/upload');
  add('priority', 'الأولوية · الرقم الأصغر أولًا', 'number', { initial: 0, attrs: { min: -1000, max: 1000, required: true } });
  add('active', 'مفعّل', 'checkbox');
  modal(row.id ? 'تعديل الإشعار' : 'إشعار جديد', async () => {
    const body = values();
    body.assetPath = await asset(true);
    const url = 'admin/room-notices/rules';
    return row.id ? api(url + '/' + row.id, 'PUT', body) : api(url, 'POST', body, key);
  }, labels);
}

export function publishingEditor(section, api, row, data) {
  if (section === 'banners') bannerEditor(api, row, data);
  else noticeEditor(api, row, data);
}
