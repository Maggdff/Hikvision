let api, reload;
export function setup(request, refresh) {
  api = request;
  reload = refresh;
}
export const extra = {
  users: 'المستخدمون',
  rooms: 'الغرف المفتوحة',
  pk: 'تحديات PK',
  sanctions: 'العقوبات',
  ledger: 'الدفتر المالي',
  packages: 'باقات الشحن',
  purchases: 'المشتريات',
  giftsLog: 'سجل الهدايا',
  requests: 'طلبات المنح',
  games: 'تشغيل الألعاب',
  rounds: 'الجولات',
  agencies: 'الوكالات',
  contracts: 'العقود',
  tickets: 'تذاكر الدعم',
  analytics: 'تحليل الهدايا',
  audit: 'سجل التدقيق',
};
const fields = {
  id: 'المعرّف',
  nameAr: 'الاسم العربي',
  nameEn: 'الاسم الإنجليزي',
  priceCoins: 'السعر بالعملات',
  tier: 'حجم التأثير',
  iconPath: 'مسار الأيقونة',
  effectPath: 'مسار التأثير',
  sectionId: 'القسم',
  imagePath: 'مسار الخلفية',
  title: 'العنوان',
  artist: 'الفنان',
  path: 'مسار الموسيقى',
  sortOrder: 'الترتيب',
  active: 'مفعّل',
  minVip: 'أدنى مستوى VIP (اختياري)',
  durationDays: 'المدة بالأيام',
  carPath: 'المركبة · مسار أو رابط HTTPS لملف SVGA',
  framePath: 'الإطار · مسار أو رابط HTTPS لملف SVGA',
  description: 'الوصف',
  startsAt: 'البداية بالتوقيت المحلي',
  endsAt: 'النهاية بالتوقيت المحلي',
  value: 'القيمة',
  public_id: 'رقم المستخدم',
  publicId: 'الرقم المميز الجديد (6 أرقام)',
  uid: 'معرّف المستخدم',
  display_name: 'الاسم',
  phone: 'الهاتف',
  email: 'البريد',
  last_seen: 'آخر زيارة للملف',
  first_seen: 'أول زيارة للملف',
  online: 'الحضور آخر 45 ثانية',
  owner_uid: 'المضيف',
  featured_rank: 'الأولوية',
  created_at: 'التاريخ',
  status: 'الحالة',
  role: 'الدور',
  actor: 'المنفّذ',
  target: 'الهدف',
  action: 'الإجراء',
  recipient: 'المستلم',
  amount: 'العملات',
  requester: 'مقدم الطلب',
  reason: 'السبب',
  vipLevel: 'مستوى العضوية',
  vip_until: 'تنتهي العضوية',
  name: 'الاسم',
  manager: 'معرّف المدير',
  host: 'معرّف المضيف',
  agency: 'معرّف الوكالة',
  starts: 'بداية العقد',
  ends: 'نهاية العقد',
  hours: 'ساعات البث المستهدفة',
  pct: 'نسبة العمولة %',
  rank: 'أولوية الظهور (0 لإلغاء التمييز)',
  resolution: 'الرد النهائي',
  subtitle: 'العنوان الفرعي',
  kind: 'النوع',
  enabled: 'السماح بجولات جديدة',
  coins: 'العملات',
  wealth: 'مستوى الثروة',
  gift_id: 'الهدية',
  sends: 'مرات الإرسال',
  credits: 'الدائن',
  currency: 'العملة',
  type: 'نوع العملية',
  subject: 'الموضوع',
  details: 'التفاصيل',
  assignee: 'المسؤول',
  reviewer: 'المراجع',
  host_uid: 'المضيف',
  winner_uid: 'الفائز',
  sender_uid: 'المرسل',
  recipient_uid: 'المستلم',
  price_coins: 'السعر',
  product_id: 'المنتج',
  duplicate_order: 'رقم طلب مكرر',
  usd_cents: 'السعر بالسنت',
  bonus_pct: 'المكافأة %',
  sort_order: 'الترتيب',
  commission_pct: 'العمولة %',
  target_hours: 'ساعات البث المستهدفة',
  expires_at: 'الانتهاء',
  revoked_at: 'تاريخ الرفع',
  revoked_by: 'رفع العقوبة',
  resolved_at: 'تاريخ الحل',
  room_a: 'الغرفة الأولى',
  room_b: 'الغرفة الثانية',
  started_at: 'البداية',
  ends_at: 'النهاية',
  reviewed_at: 'تاريخ المراجعة',
  duration: 'الساعات (0 للعقوبة الدائمة)',
};
const schema = {
  gifts: 'nameAr nameEn priceCoins tier iconPath effectPath minVip sortOrder active',
  themes: 'nameAr nameEn imagePath sortOrder active',
  tracks: 'title artist path sortOrder active',
  vip: 'priceCoins durationDays carPath framePath active',
  events: 'title description startsAt endsAt',
  settings: 'value',
  giftSections: 'nameAr iconPath sortOrder active',
  storeSections: 'nameAr kind iconPath sortOrder active',
  agencies: 'name manager',
  contracts: 'agency host starts ends hours pct',
  requests: 'recipient amount reason',
};
function el(tag, text) {
  const e = document.createElement(tag);
  if (text != null) e.textContent = text;
  return e;
}
function button(text, fn) {
  const b = el('button', text);
  b.type = 'button';
  b.onclick = fn;
  return b;
}
export function modal(title, save, inputs = []) {
  const dialog = document.querySelector('dialog'),
    form = document.querySelector('#editor');
  const submit = el('button', 'تأكيد'),
    error = el('output'),
    cancel = button('إلغاء', () => dialog.close());
  cancel.className = 'secondary';
  form.replaceChildren(el('h2', title), ...inputs, error, submit, cancel);
  dialog.oncancel = (e) => {
    if (submit.disabled) e.preventDefault();
  };
  dialog.onclose = () => {
    if (!dialog.open) {
      form.onsubmit = null;
      form.replaceChildren();
    }
  };
  form.onsubmit = async (e) => {
    e.preventDefault();
    if (submit.disabled) return;
    submit.disabled = cancel.disabled = true;
    try {
      const result = await save();
      dialog.close();
      if (result?.voiceSynced === false) alert('أُغلقت الغرفة في قاعدة البيانات وتعذرت مزامنة الصوت');
      reload(result?.vipReceipt || result?.creditReceipt);
    } catch (err) {
      error.textContent = err.message;
    } finally {
      submit.disabled = cancel.disabled = false;
    }
  };
  dialog.showModal();
}
function form(title, names, row, save, base, choices = {}) {
  const controls = {};
  const labels = names.map((key) => {
    const label = el('label', fields[key]);
    const input = (controls[key] = el(key === 'tier' || choices[key] ? 'select' : 'input'));
    input.name = key;
    if (choices[key]) {
      for (const [value, text] of choices[key]) input.add(new Option(text, value));
      if (key === 'kind' && row.id) input.disabled = true;
    } else if (key === 'tier')
      for (const [value, text] of [
        ['small', 'صغير'],
        ['medium', 'متوسط'],
        ['large', 'كبير'],
      ])
        input.add(new Option(text, value));
    else if (key === 'active') input.type = 'checkbox';
    else if (['startsAt', 'endsAt'].includes(key)) input.type = 'datetime-local';
    else if (['starts', 'ends'].includes(key)) input.type = 'date';
    else if (
      'coins usd_cents sort_order sortOrder value priceCoins minVip durationDays amount pct hours rank duration'.split(' ').includes(key)
    ) {
      input.type = 'number';
      input.min = { sort_order: -10000, sortOrder: -1000, pct: 0, rank: 0, duration: 0 }[key] ?? 1;
      input.max =
        {
          coins: 1000000000, usd_cents: 100000000, sort_order: 10000,
          minVip: 12,
          durationDays: 365,
          sortOrder: 1000,
          value: 100000,
          pct: 100,
          amount: 1000000,
          rank: 10000,
          duration: 87600,
        }[key] ?? 2147483647;
      if (key === 'pct') input.step = '0.01';
    }
    if (key === 'publicId') {
      input.inputMode = 'numeric';
      input.dir = 'ltr';
      input.maxLength = 6;
      input.pattern = '[1-9][0-9]{5}';
      input.placeholder = '123456';
      input.oninput = () => {
        input.value = input.value.replace(/[٠-٩۰-۹]/g, c => String(c.charCodeAt(0) & 15));
      };
    }
    if (key === 'id') input.pattern = '[a-z0-9_]{2,32}';
    input.required =
      !['description', 'subtitle', 'artist', 'active', 'minVip'].includes(key) &&
      !key.endsWith('Path') &&
      !(key === 'priceCoins' && row.level);
    input.value = row[key] ?? { sortOrder: row.sort_order ?? 0, tier: 'small' }[key] ?? choices[key]?.[0]?.[0] ?? '';
    if (key === 'active') input.checked = row.active ?? true;
    label.append(input);
    if(key.endsWith('Path')||key==='path'){
      const preview=el('div');
      const display=button('معاينة',()=>{
        preview.replaceChildren();
        try{
          const url=new URL(input.value.trim(),base?base.replace(/\/?$/,'/'):undefined);
          if(!input.value.trim()||url.protocol!=='https:'||!['raw.githubusercontent.com','cdn.jsdelivr.net'].includes(url.hostname))throw Error();
          if(!/\.(webp|png|jpe?g|gif|mp3|m4a|ogg|mp4)$/i.test(url.pathname))throw Error();
          const media=el(/\.mp4$/i.test(url.pathname)?'video':/\.(mp3|m4a|ogg)$/i.test(url.pathname)?'audio':'img');
          media.controls=true;
          media.onerror=()=>preview.replaceChildren('تعذر تحميل الملف');
          media.src=url.href;
          preview.append(media);
        }catch{preview.textContent='المعاينة متاحة لصور وصوت وفيديو GitHub و jsDelivr فقط'}
      });
      input.oninput=()=>preview.replaceChildren();
      const wrap=el('div');
      wrap.append(label,display,preview);
      return wrap;
    }
    return label;
  });
  modal(
    title,
    () => {
      const body = {};
      for (const [key, i] of Object.entries(controls)) {
        body[key] =
          i.type === 'number'
            ? i.value === ''
              ? null
              : i.valueAsNumber
            : i.type === 'checkbox'
              ? i.checked
              : i.type === 'datetime-local'
                ? new Date(i.value).toISOString()
                : i.value.trim();
      }
      return save(body);
    },
    labels,
  );
}
Object.assign(extra, {
  monthly:'الإيراد المحاسبي الشهري',hosts:'أداء المضيفين',online:'حضور الغرف الآن',
  words: 'الكلمات المحظورة',
  deletions: 'مراجعة طلبات الحذف',
  activity: 'زيارات الملف والعودة',
  usage: 'استخدام الألعاب',
  popular: 'الغرف الأكثر استقبالًا للهدايا',
  revenue: 'الإيراد المحاسبي اليومي',
});
Object.assign(fields, {
  occupied_rooms:'غرف فيها حضور',seated_hours:'ساعات حضور المضيف على مقعد',
  word: 'الكلمة',
  created_by: 'المشرف',
  requested_at: 'تاريخ الطلب',
  decision: 'القرار',
  decided_at: 'تاريخ القرار',
  day: 'اليوم',
  month: 'الشهر',
  net: 'الصافي',
  visitors: 'زيارات فريدة',
  first_visits: 'زيارة أولى',
  returned_next_day: 'عاد في اليوم التالي',
  rounds: 'الجولات',
  finished: 'المكتملة',
});
Object.assign(extra, { sessions: 'جلسات الموظفين', alerts: 'رفض دخول الإدارة خلال 24 ساعة' });
Object.assign(fields, {
  signed_at: 'وقت المصادقة بالثواني',
  signed_in: 'تسجيل الدخول',
  refusals: 'محاولات مرفوضة',
  latest: 'آخر رفض',
  moderators: 'المشرفون',
});
const put = (k, id, body) => api('admin/console/' + k + '/' + encodeURIComponent(id), 'PUT', body);
const sectionPaths = { giftSections: 'gift-sections', storeSections: 'store-sections' };
const kinds = {
  home: 'الرئيسية', avatar: 'إطار الصورة', mic: 'الميكروفون', wave: 'الموجة الصوتية',
  entry: 'الدخول', card: 'البطاقة', ring: 'الخاتم', title: 'اللقب',
};
export function edit(k, row, rows, base, catalog = {}) {
  const names = schema[k].split(' ');
  const choices = {};
  if (k === 'storeSections') {
    choices.kind = Object.entries(kinds).filter(([kind]) => row.id ? kind === row.kind : kind !== 'home');
  }
  if (k === 'gifts') {
    const sections = catalog.giftSections;
    if (sections?.length) {
      choices.sectionId = sections
        .map((section) => [section.id, section.nameAr + (section.active ? '' : ' (متوقف)')]);
      names.splice(2, 0, 'sectionId');
    }
  }
  if (!row.id && (sectionPaths[k] || ['gifts', 'themes', 'tracks'].includes(k))) names.unshift('id');
  const requestId = crypto.randomUUID();
  form(
    row.title || row.nameAr || extra[k] || (row.level ? 'VIP ' + row.level : 'إضافة'),
    names,
    row,
    (body) => {
      if (k === 'events') {
        if (body.endsAt <= body.startsAt) throw Error('النهاية يجب أن تلي البداية');
        return api('admin/events', 'POST', body);
      }
      if (k === 'requests') return put(k, requestId, { ...body, action: 'request' });
      if (extra[k]) return put(k, row.id ?? 'new', body);
      if (body.id && rows.some((r) => r.id === body.id)) throw Error('المعرّف مستخدم');
      const id = row.id ?? row.level ?? body.id;
      delete body.id;
      if (k === 'vip' && body.active && !body.priceCoins) throw Error('أدخل السعر قبل التفعيل');
      if (sectionPaths[k]) body.createOnly = !row.id;
      return api('admin/' + (sectionPaths[k] || k) + '/' + encodeURIComponent(id), 'PUT', body);
    },
    base,
    choices,
  );
}
export function editPerks(row, perks, levels = []) {
  const skins = {
    entry_effects:'شريط دخول الغرفة', animated_cover:'خلفية الملف الشخصي', profile_effect:'سكين البطاقة التعريفية',
    profile_decor:'زخرفة الملف الشخصي', exclusive_bubble:'خلفية فقاعة الدردشة'
  };
  const labels = {...skins, premium_profile:'إطار الصورة', car:'مركبة الدخول', colored_nick:'الاسم المستعار الملون',
    kick_immunity:'حصانة الطرد والحظر إلا من مالك الغرفة', ban_protection:'حصانة الحظر إلا من مالك الغرفة',
    more_friends:'حد الأصدقاء بالنسبة المئوية', follow_bonus:'حد المتابعة بالنسبة المئوية'};
  const search = el('input'), copy = el('select'), count = el('p');
  search.placeholder = 'بحث في الامتيازات';
  copy.add(new Option('نسخ امتيازات مستوى آخر…',''));
  for (const l of levels) if (l.level !== row.level) copy.add(new Option('VIP ' + l.level, l.level));
  const inputs = perks.map(({key, title}) => {
    const label = el('label', labels[key] || title), check = el('input'), box = el('div');
    check.type='checkbox';
    check.name=key;
    label.prepend(check);
    box.append(label);
    const ratio = ['more_friends','follow_bonus'].includes(key);
    const value = el('input');
    const isName = key==='colored_name' || key==='colored_nick';
    if (isName) box.append(el('small','تأثير شفاف فوق الاسم · رابط SVGA اختياري'));
    if (skins[key] || ratio || isName) {
      value.type = ratio ? 'number' : 'url';
      value.dir = 'ltr';
      value.placeholder = ratio ? '150' : isName ? 'https://…/name.svga' : 'https://…/image.webp';
      if (ratio) {value.min=100;value.max=1000;}
      else value.maxLength=1024;
      box.append(value);
    }
    function sync() {
      value.hidden=value.disabled=!check.checked;
    }
    check.onchange=()=>{sync();update()};
    return {key,box,check,value,load(list){
      const current=list.find(p=>p.key===key);
      check.checked=!!current;
      value.value=ratio ? (current?.value || '150').replace(/%$/,'') : current?.value || '';
      sync();
    }};
  });
  function update() {
    count.textContent=inputs.filter(p=>p.check.checked).length+' من '+inputs.length+' امتياز';
    for (const p of inputs) p.box.hidden=!p.box.textContent.includes(search.value.trim());
  }
  function fill(list){for (const p of inputs) p.load(list); update()}
  fill(row.perks);
  search.oninput=update;
  copy.onchange=()=>{
    const source=levels.find(l=>l.level===Number(copy.value));
    if(source && globalThis.confirm('استبدال اختيارات النموذج بامتيازات VIP '+source.level+'؟ لن تحفظ حتى التأكيد.')) fill(source.perks);
    copy.value='';
  };
  modal('امتيازات VIP ' + row.level, () => api('admin/vip/' + row.level + '/perks', 'PUT', {
    perks: inputs.filter(p=>p.check.checked).map(p=>({key:p.key,value:p.value.value.trim() || null})),
  }), [el('p','يمكن وضع رابط HTTPS مباشر لملف SVGA فوق الاسم الملون أو في الزخارف والخلفيات. عند وجود تأثيرين للاسم يُعرض تأثير الاسم الملون أولًا. اترك رابط الصورة فارغًا لاستخدام التصميم المدمج أو أضف رابط HTTPS مباشرًا بصيغة WebP أو PNG أو GIF أو JPG. من تعديل المستوى يمكنك تخصيص ملفات SVGA للمركبة والإطار. النسبة الافتراضية للحدود الإضافية 150٪.'),search,copy,count,...inputs.map(p=>p.box)]);
}
function packageEditor(row = {}) {
  const existing = !!row.id;
  const names = [...(existing ? [] : ['product_id']), 'coins','usd_cents','sort_order','active'];
  form(existing ? 'تعديل الباقة · '+row.product_id : 'إضافة باقة Google Play',names,
    {sort_order:0,active:true,...row}, b => api('admin/packages/'+encodeURIComponent(row.id || 'new'),'PUT',
      {...b,product_id:row.product_id || b.product_id}));
  const note=el('p','السعر بالسنت للعرض فقط. السعر الفعلي يحدده Google Play. لتعريف منتج مختلف أضف باقة جديدة.');
  document.querySelector('#editor h2').after(note);
}
function actions(k, r, role) {
  const items = [];
  if (k === 'packages' && role === 'owner') items.push(button('تعديل الباقة',()=>packageEditor(r)));
  if (k === 'users' && role === 'owner' && r.public_id) {
    const label = (r.display_name || r.uid) + ' · ID ' + r.public_id;
    const snapshot = { current: r.public_id, expectedLevel: r.vip ?? null, expectedUntil: r.vip_until ?? null };
    items.push(button(r.vip ? 'تعديل أو تمديد VIP' : 'منح VIP', () => {
      const choices = Array.from({length:12}, (_,i) => [String(i+1), 'VIP ' + (i+1)]);
      form('عضوية ' + label, ['vipLevel','durationDays','reason'], {vipLevel:r.vip || 1,durationDays:30}, async b => {
        const level = Number(b.vipLevel);
        const operation = !r.vip ? 'منح' : r.vip === level ? 'تمديد' : 'استبدال العضوية الحالية وإلغاء مدتها المتبقية ومنح';
        if (!globalThis.confirm(operation + ' VIP ' + level + ' لمدة ' + b.durationDays + ' يوم لحساب ' + label + '؟'))
          throw Error('لم يتم تغيير العضوية');
        const {membership} = await put(k,r.uid,{...snapshot, action:'grantVip',level, durationDays:b.durationDays, reason:b.reason});
        return {vipReceipt:'تم منح ' + label + ' عضوية VIP ' + level + ' حتى ' + new Date(membership.expiresAt).toLocaleString('ar')};
      }, null, {vipLevel: choices});
      document.querySelector('#editor h2').after(el('p', (r.vip ? 'VIP ' + r.vip + ' حتى ' + new Date(r.vip_until).toLocaleString('ar') + '. ' : '') +
        'نفس المستوى يمدد المدة. تغيير المستوى يبدأ من الآن. لا تخصم أي كوينز.'));
    }));
    if (r.vip) items.push(button('إلغاء VIP', () =>
      form('إنهاء VIP ' + r.vip + ' فورًا · ' + label, ['reason'], {}, async b => {
        if (!globalThis.confirm('إنهاء عضوية ' + label + ' وإلغاء الامتيازات الآن؟')) throw Error('لم يتم الإلغاء');
        await put(k,r.uid,{...snapshot, action:'revokeVip',reason:b.reason});
        return {vipReceipt:'تم إلغاء عضوية ' + label};
      })));
    items.push(button('شحن كوينز', () => {
      const requestId = crypto.randomUUID();
      const account = (r.display_name || r.uid) + ' · ID ' + r.public_id;
      form('شحن كوينز إلى ' + account, ['amount', 'reason'], {}, async b => {
        if (b.reason.trim().length < 3 || b.reason.trim().length > 200)
          throw Error('اكتب سبب الشحن من 3 إلى 200 حرف');
        if (!globalThis.confirm('تأكيد إضافة ' + b.amount + ' كوينز إلى ' + account + '؟'))
          throw Error('لم يتم الشحن');
        const result = await put(k, r.uid, { ...b, current: r.public_id, action: 'ownerCredit', requestId });
        return {creditReceipt: 'تم شحن ' + b.amount + ' كوينز لحساب ' + account + ' · الرصيد الجديد ' + result.balance};
      });
      document.querySelector('#editor h2').after(el('p',
        'الرصيد الحالي ' + r.coins + ' كوينز. تُضاف الكمية مباشرةً وتُسجّل في سجل التدقيق.'));
    }));
  }
  if (k === 'users' && role === 'owner' && r.public_id)
    items.push(button('منح رقم مميز', () =>
      form('تغيير رقم ' + (r.display_name || r.uid) + ' · ' + r.public_id, ['publicId'], {}, b =>
        put(k, r.uid, { action: 'assignPublicId', current: r.public_id, publicId: Number(b.publicId) }),
      ),
    ));
  if (k === 'sessions' && !r.revoked_at)
    items.push(
      button('إنهاء جلسة الإدارة', () =>
        modal('إنهاء جلسة ' + r.uid, () =>
          put(k, r.uid, { action: 'revoke', signedAt: Number(r.signed_at) }),
        ),
      ),
    );
  if (k === 'words')
    items.push(
      button('إزالة', () =>
        modal('إزالة «' + r.word + '»؟', () => put(k, 'word', { word: r.word, action: 'remove' })),
      ),
    );
  if (k === 'deletions' && !r.decision)
    for (const [action, title] of [
      ['reviewed', 'تسجيل المراجعة دون حذف'],
      ['rejected', 'رفض'],
    ])
      items.push(
        button(title, () =>
          form(title + ' · ' + r.uid, ['reason'], {}, (b) => put(k, r.uid, { action, ...b })),
        ),
      );
  const action = (name, body, id = r.id, detail = '') =>
    items.push(button(name, () => modal(name + ' · ' + detail + ' ' + id, () => put(k, id, body))));
  if (k === 'requests' && role === 'owner' && r.status === 'pending') {
    for (const [key, label] of [
      ['approved', 'اعتماد'],
      ['rejected', 'رفض'],
    ])
      action(label, { action: key }, r.id, r.amount + ' عملة إلى ' + r.recipient + ' · ' + r.reason);
  }
  if (k === 'rooms') {
    if (role !== 'moderator')
      for (const [action, title] of [
        ['promote', 'تعيين مشرف'],
        ['demote', 'إزالة مشرف'],
      ])
        items.push(
          button(title, () =>
            form(title + ' · ' + r.title, ['uid'], {}, (b) => put(k, r.id, { ...b, action })),
          ),
        );
    action('إغلاق الغرفة', { action: 'close' }, r.id, r.title);
    items.push(
      button('ترتيب', () =>
        form(r.title, ['rank'], { rank: r.featured_rank }, (b) => put(k, r.id, { ...b, action: 'rank' })),
      ),
    );
  }
  if (k === 'sanctions' && !r.revoked_at) action('رفع العقوبة', { action: 'revoke' }, r.id, r.uid);
  if (k === 'games') action(r.enabled ? 'إيقاف الجولات الجديدة' : 'تفعيل', { enabled: !r.enabled }, r.kind);
  if (k === 'tickets' && !r.resolved_at) {
    if (!r.assignee) action('استلام', { action: 'assign' });
    else
      items.push(button('الرد والإغلاق', () => form(r.subject, ['resolution'], {}, (b) => put(k, r.id, b))));
  }
  return items;
}
function csv(rows, keys) {
  const cell = (v) =>
    '"' +
    String(v ?? '')
      .replace(/^[\s\u0000-\u001f]*[=+@-]/, (s) => "'" + s)
      .replaceAll('"', '""') +
    '"';
  const data = [keys.map((k) => fields[k] || k), ...rows.map((r) => keys.map((k) => r[k]))]
    .map((row) => row.map(cell).join(','))
    .join('\r\n');
  const a = el('a');
  a.download = 'voiceup.csv';
  a.href = URL.createObjectURL(new Blob(['\ufeff', data], { type: 'text/csv' }));
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}
export function renderTable(k, role, content, current) {
  let offset = 0,
    query = '',
    revision = 0;
  const tools = el('div'),
    search = el('input'),
    result = el('section');
  tools.className = 'tools';
  search.type = 'search';
  search.placeholder = k === 'users' ? 'ابحث برقم المستخدم أو اسمه' : 'بحث في السجلات';
  if (k === 'users') search.oninput = () => { search.value = search.value.replace(/[٠-٩۰-۹]/g,c=>String(c.charCodeAt(0)&15)); };
  function run() {
    update().catch((e) => {
      if (current()) result.textContent = e.message;
    });
  }
  const find = () => {
    query = search.value.trim();
    offset = 0;
    run();
  };
  search.onkeydown = (e) => {
    if (e.key === 'Enter') find();
  };
  tools.append(search, button('بحث', find));
  if (k === 'words')
    tools.append(
      button('إضافة كلمة', () =>
        form('حظر كلمة', ['word'], {}, (b) => put(k, 'word', { ...b, action: 'add' })),
      ),
    );
  if (['agencies', 'contracts'].includes(k) || (k === 'requests' && role === 'accountant'))
    tools.append(button('إضافة +', () => edit(k, {})));
  if (k === 'sanctions')
    for (const [key, label] of [
      ['ban', 'حظر'],
      ['mute', 'كتم الكتابة'],
    ])
      tools.append(
        button(label, () =>
          form(label, ['uid', 'duration', 'reason'], {}, (b) =>
            put(k, b.uid, { action: key, hours: b.duration, reason: b.reason }),
          ),
        ),
      );
  if (k === 'packages' && role === 'owner') tools.append(button('إضافة باقة',()=>packageEditor()));
  content.append(tools, result);
  async function update() {
    const n = ++revision;
    const { rows, more } = await api('admin/console/' + k + '?' + new URLSearchParams({ q: query, offset }));
    if (n !== revision || !current()) return;
    const keys = Object.keys(rows[0] || {}),
      bar = el('div'),
      scroll = el('div'),
      table = el('table');
    scroll.className = 'scroll';
    bar.className = 'tools';
    const head = table.createTHead().insertRow(),
      body = table.createTBody();
    let selected=rows;
    function paint(data) {
      selected=data;
      body.replaceChildren();
      for (const r of data) {
        const tr = body.insertRow();
        for (const key of keys) {
          const v = r[key];
          tr.insertCell().textContent = typeof v === 'boolean' ? (v ? 'نعم' : 'لا') : (v ?? '—');
        }
        const ownerRow = k === 'users' && role === 'owner';
        tr.insertCell(ownerRow ? 1 : -1).append(...actions(k, r, role));
      }
    }
    for (const key of keys) {
      let dir = 1;
      const th = el('th');
      th.append(
        button(fields[key] || key, () => {
          paint(
            [...selected].sort(
              (a, b) => dir * String(a[key]).localeCompare(String(b[key]), 'ar', { numeric: true }),
            ),
          );
          dir *= -1;
        }),
      );
      head.append(th);
    }
    if (k === 'users' && role === 'owner' && keys.length) head.insertCell(1).textContent = 'إجراءات المالك';
    if(rows.length){
      const column=['status','kind','type','enabled','active','currency','role'].find(x=>keys.includes(x));
      if(column){
        const select=el('select');
        select.add(new Option('كل القيم في الصفحة',''));
        for(const value of new Set(rows.map(r=>String(r[column]))))select.add(new Option(value,value));
        select.onchange=()=>{selected=rows.filter(r=>!select.value||String(r[column])===select.value);paint(selected)};
        bar.append(select);
      }
      bar.append(button('تصدير الصفحة CSV', () => csv(selected, keys)));
    }
    if (offset)
      bar.append(
        button('السابق', () => {
          offset -= 100;
          run();
        }),
      );
    if (more)
      bar.append(
        button('التالي', () => {
          offset += 100;
          run();
        }),
      );
    if (!rows.length) bar.append(el('span', 'لا توجد سجلات مطابقة'));
    if (k === 'analytics' && rows.length) {
      const chart = el('section');
      chart.append(el('h2', 'مرات إرسال الهدايا خلال 30 يومًا'));
      for (const r of rows.slice(0, 10)) {
        const meter = el('progress');
        meter.max = Number(rows[0].sends);
        meter.value = Number(r.sends);
        const line = el('div');
        line.append(
          button(r.gift_id + ' · ' + r.sends, () => paint([r])),
          meter,
        );
        chart.append(line);
      }
      bar.append(
        chart,
        button('عرض الكل', () => paint(rows)),
      );
    }
    paint(rows);
    scroll.append(table);
    result.replaceChildren(bar, scroll);
  }
  return update;
}
