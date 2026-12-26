import { renderArcade } from './arcade.js';
const $ = (s) => document.querySelector(s);
const content = $('#content'),
  notice = $('#notice'),
  dialog = $('dialog'),
  editor = $('#editor');
import { appearancePanel, publishingEditor, productEditor } from './publishing.js';
const tabs = {
  appearance: 'إعلان الدخول والشريط السفلي',
  home: 'نظرة عامة',
  arcade: 'ألعاب الويب',
  reports: 'بلاغات الغرف',
  gifts: 'الهدايا',
  giftSections: 'أقسام الهدايا',
  frames: 'منتجات المتجر',
  storeSections: 'أقسام المتجر',
  banners: 'الإعلانات',
  notices: 'إشعارات الغرف',
  themes: 'خلفيات الغرف',
  tracks: 'الموسيقى',
  vip: 'عضويات VIP',
  events: 'الفعاليات',
  settings: 'الإعدادات',
};
import { extra, renderTable, modal, edit, editPerks, setup } from './tools.js';
Object.assign(tabs, extra);
let role,
  allowed = [],
  refresh;
$('#mode').onclick = () => document.body.classList.toggle('dark');
setup(api, (message) => show(page, message || 'تم الحفظ'));
const routes = { banners: 'admin/banners', notices: 'admin/room-notices', reports: 'admin/room-reports', settings: 'admin/settings', vip: 'vip', events: 'events' };
const settings = {
  follow_limit: 'حد المتابعة',
  friend_limit: 'حد الأصدقاء',
  invite_reward_inviter: 'مكافأة الداعي',
  invite_reward_invitee: 'مكافأة المدعو',
  family_max_members: 'أعضاء العائلة',
};
function el(tag, text, cls) {
  const node = document.createElement(tag);
  if (text != null) node.textContent = text;
  if (cls) node.className = cls;
  return node;
}
function btn(title, fn, cls) {
  const b = el('button', title, cls);
  b.type = 'button';
  b.onclick = fn;
  return b;
}
for (let i = 0; i < 46; i++) {
  const line = document.createElementNS('http://www.w3.org/2000/svg', 'line');
  const h = 4 + Math.sin((i / 45) * Math.PI) ** 2 * (34 + 27 * Math.cos(i * 0.73));
  for (const [k, v] of Object.entries({
    x1: 3 + i * 7,
    x2: 3 + i * 7,
    y1: 75 - h,
    y2: 75 + h,
    opacity: 0.5 + h / 130,
  }))
    line.setAttribute(k, v);
  $('#wave').append(line);
}
let token,
  timer,
  rev = 0,
  page = 'home';
function logout(reason = '') {
  rev++;
  clearTimeout(timer);
  clearInterval(refresh);
  token = null;
  dialog.close();
  editor.replaceChildren();
  content.replaceChildren();
  $('#panel').hidden = true;
  $('#gate').hidden = false;
  $('#google-login').hidden = false;
  globalThis.google?.accounts.id.disableAutoSelect();
  $('output').textContent = reason;
}
$('#logout').onclick = () => logout();
async function api(path, method = 'GET', body, requestId) {
  const binary = body instanceof Blob;
  const session = token;
  if (!session) throw Error('سجّل الدخول');
  const res = await fetch('/v1/' + path, {
    method,
    redirect: 'error',
    cache: 'no-store',
    headers: {
      Authorization: 'Bearer ' + token,
      ...(body ? { 'Content-Type': binary ? 'application/octet-stream' : 'application/json' } : {}),
      ...(requestId ? { 'Idempotency-Key': requestId } : {}),
    },
    body: binary ? body : JSON.stringify(body),
  });
  if (session !== token) throw Error('انتهت الجلسة');
  if (path.startsWith('admin/arcade') && !res.ok && res.status!==401) {
    const code=(await res.json().catch(()=>({}))).error;
    const messages={artifact_pipeline_not_configured:'لم يربط مخزن الحزم المعتمد.',artifact_unavailable:'الحزمة المعتمدة غير متاحة.',artifact_not_approved:'لا تطابق الحزمة سجل البناء المعتمد.',independent_review_required:'يلزم مالك غير منشئ المسودة.',release_changed:'تغير الإصدار النشط. حدّث الصفحة.',owner_required:'هذا الإجراء للمالك فقط.'};
    throw Error(messages[code]||('تعذّر تنفيذ الإجراء ('+res.status+').'));
  }
  if ([401, 403].includes(res.status)) {
    const msg = res.status === 401 ? 'انتهت الجلسة' : 'لا تملك صلاحية الإدارة';
    logout(msg);
    throw Error(msg);
  }
  if (!res.ok && path.startsWith('admin/console/users/')) {
    const { error } = await res.json().catch(() => ({}));
    throw Error(({
      duplicate_grant: 'سُجّل هذا الطلب سابقًا. راجع الرصيد وسجل التدقيق قبل إنشاء طلب آخر.',
      public_id_taken: 'الرقم محجوز لمستخدم أو غرفة. اختر رقمًا آخر.',
      stale_vip: 'تغيرت العضوية. حدّث قائمة المستخدمين وأعد المحاولة.',
      invalid_perks: 'تحقق من الامتيازات والنسب المدخلة.',
      invalid_path: 'تحقق من نوع الملف ومساره أو رابط HTTPS المباشر.',
      stale_public_id: 'تغيّر رقم المستخدم. حدّث القائمة وحاول مجددًا.',
      unchanged_id: 'أدخل رقمًا مختلفًا عن الرقم الحالي.',
      invalid_number: body?.action === 'ownerCredit' ? 'أدخل من 1 إلى 1,000,000 كوينز' : 'أدخل ستة أرقام تبدأ برقم غير الصفر.',
    })[error] || 'تعذّر تنفيذ العملية. راجع البيانات وحاول مجددًا.');
  }
  if (res.status === 409 && path.startsWith('admin/packages/')) throw Error('معرّف Google Play مستخدم أو تغيّرت الباقة.');
  if (!res.ok && path === 'admin/appearance/upload') throw Error('تعذّر رفع الصورة. اختر PNG أو JPG أو WebP أو أدخل رابط HTTPS.');
  if (!res.ok && path.startsWith('admin/frames/')) {
    const { error } = await res.json().catch(() => ({}));
    const messages = {
      storage_not_configured: 'التخزين غير مهيأ. استخدم رابط HTTPS للمنتج.',
      storage_failed: 'تعذّر رفع الملف. تحقق من إعدادات التخزين أو استخدم رابطًا.',
      invalid_store_asset: 'تحقق من ملف SVGA أو مساره.',
      product_exists: 'معرّف المنتج مستخدم. اختر معرّفًا مختلفًا.',
    };
    throw Error(messages[error] || 'تعذّر حفظ المنتج. تحقق من البيانات وحاول مجددًا.');
  }
  if (!res.ok)
    throw Error(
      res.status === 400
        ? 'تحقق من القيم والمسارات'
        : res.status === 409
          ? 'تغيرت البيانات، حدّث الصفحة'
          : 'تعذّر إتمام الطلب (' + res.status + ')',
    );
  return res.status === 204 ? null : res.json();
}
const googleButton = $('#google-login');
const retry = $('#retry-login');
function loadGoogle() {
  if (globalThis.google?.accounts?.id) return Promise.resolve();
  return new Promise((resolve, reject) => {
    const script = el('script');
    script.src = 'https://accounts.google.com/gsi/client?hl=ar';
    script.onload = resolve;
    script.onerror = () => reject(Error('تعذّر تحميل تسجيل الدخول عبر Google'));
    document.head.append(script);
  });
}
async function prepareLogin() {
  retry.hidden = true;
  $('output').textContent = 'جارٍ تجهيز تسجيل الدخول…';
  try {
    const response = await fetch('/api/config', { cache: 'no-store' });
    const { key, googleClientId, error } = await response.json();
    if (!response.ok || !key || !googleClientId) {
      throw Error(error === 'database_not_configured' ? 'قاعدة البيانات غير مهيأة' : 'تحقق من إعدادات Google وFirebase');
    }
    await loadGoogle();
    const provider = globalThis.google.accounts.id;
    provider.initialize({
      client_id: googleClientId,
      callback: (result) => signIn(key, result.credential),
      auto_select: false,
    });
    googleButton.replaceChildren();
    provider.renderButton(googleButton, { theme: 'outline', size: 'large', locale: 'ar', text: 'signin_with' });
    $('output').textContent = '';
  } catch (err) {
    $('output').textContent = err.message;
    retry.hidden = false;
  }
}
retry.onclick = prepareLogin;
prepareLogin();

async function signIn(key, credential) {
  if (googleButton.hidden || !credential) return;
  googleButton.hidden = true;
  $('output').textContent = 'جارٍ التحقق من صلاحيات الإدارة…';
  try {
    const res = await fetch(
      'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=' + encodeURIComponent(key),
      {
        method: 'POST',
        redirect: 'error',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          requestUri: document.location.origin + '/admin/',
          postBody: new URLSearchParams({ id_token: credential, providerId: 'google.com' }).toString(),
          returnSecureToken: true,
          autoCreate: false,
        }),
      },
    );
    const data = await res.json();
    if (!res.ok || !data.idToken) throw Error('تعذّر الدخول. استخدم حساب Google المرتبط بحساب الإدارة.');
    token = data.idToken;
    const session = await api('admin/session');
    role = session.role;
    allowed = session.sections;
    for (const b of $('nav').children)
      b.hidden = b.dataset.key !== 'home' && !allowed.includes(b.dataset.key);
    timer = setTimeout(() => logout('انتهت الجلسة'), Math.min(3550, Number(data.expiresIn) || 3550) * 1000);
    $('#gate').hidden = true;
    $('#panel').hidden = false;
    show('home');
  } catch (err) {
    logout(err instanceof TypeError ? 'تعذّر الاتصال بالخدمة' : err.message);
  }
}
for (const [k, title] of Object.entries(tabs)) {
  const b = btn(title, () => show(k));
  b.dataset.key = k;
  $('nav').append(b);
}
$('#reload').onclick = () => show(page);
async function show(k, msg = '') {
  clearInterval(refresh);
  page = k;
  const request = ++rev;
  for (const b of $('nav').children) b.setAttribute('aria-current', String(b.dataset.key === k));
  $('header h1').textContent = tabs[k];
  content.replaceChildren();
  notice.textContent = 'جارٍ التحميل…';
  try {
    if (k === 'home') {
      const results = await Promise.allSettled(
        ['gifts', 'reports', 'vip', 'events'].map((key) =>
          allowed.includes(key) ? api(routes[key] || 'admin/catalog') : null,
        ),
      );
      if (request !== rev) return;
      const [catalog, reports, vip, events] = results.map((r) => r.value);
      const grid = el('div', null, 'grid');
      for (const key of allowed) {
        const rows =
          { reports: reports?.reports, vip: vip?.levels, events: events?.events }[key] ?? catalog?.[key];
        const tile = btn(tabs[key], () => show(key), 'tile');
        tile.append(el('b', rows?.length ?? (extra[key] || ['appearance', 'notices', 'banners', 'settings'].includes(key) ? '←' : 'غير متاح')));
        grid.append(tile);
      }
      content.append(grid);
    } else if (k === 'appearance') {
      const [data, ads] = await Promise.all([api('appearance'), api(allowed.includes('banners') ? 'admin/banners' : 'banners')]);
      if (request !== rev) return;
      appearancePanel(content,api,data,ads.banners);
    } else if (k === 'arcade') {
      await renderArcade(content, {api,role,modal,current:()=>request===rev});
    } else if (extra[k]) {
      const update = renderTable(k, role, content, () => request === rev);
      await update();
      if (['rooms','online'].includes(k) && request === rev)
        refresh = setInterval(() => {
          if (!dialog.open && !document.hidden) update().catch((err) => (notice.textContent = err.message));
        }, 15000);
    } else {
      const data = await api(routes[k] || 'admin/catalog');
      if (request !== rev) return;
      const rows =
        k === 'vip'
          ? data.levels
          : k === 'settings'
            ? Object.entries(data.settings)
                .filter(([id]) => Object.hasOwn(settings, id))
                .map(([id, value]) => ({ id, value, title: settings[id] }))
            : k === 'notices' ? data.rules : data[k];
      list(k, rows, data);
    }
    notice.textContent = msg;
  } catch (err) {
    if (request === rev) notice.textContent = err.message + ' · حاول التحديث';
  }
}
function list(k, rows, data) {
  const publishing = k === 'notices' || k === 'banners';
  function openEditor(row) {
    if (k === 'frames') return productEditor(api, row, data);
    if (publishing) return publishingEditor(k, api, row, data);
    return edit(k, row, rows, data.assetsBaseUrl, data);
  }
  const tools = el('div', null, 'tools'),
    search = el('input'),
    results = el('div');
  search.type = 'search';
  search.placeholder = 'بحث بالاسم أو المعرّف';
  tools.append(search);
  const filter=el('select');
  if(rows.some(r=>typeof r.active==='boolean')){
    for(const [label,value] of [['كل الحالات',''],['مفعّل','true'],['متوقف','false']])filter.add(new Option(label,value));
    filter.onchange=()=>search.oninput();
    tools.append(filter);
  }
  const sectionFilter = el('select');
  if (k === 'frames') {
    sectionFilter.setAttribute('aria-label', 'تصفية حسب القسم');
    sectionFilter.add(new Option('كل الأقسام', ''));
    for (const section of data.storeSections) {
      if (section.kind !== 'home') sectionFilter.add(new Option(section.nameAr, section.id));
    }
    sectionFilter.onchange = () => search.oninput();
    tools.append(sectionFilter, btn('إضافة منتج', () => openEditor({ sectionId: sectionFilter.value })));
  } else if (publishing || !routes[k] || k === 'events') {
    tools.append(btn(k === 'storeSections' ? 'إضافة قسم' : 'إضافة +', () => openEditor({})));
  }
  content.append(tools, results);
  search.oninput = () => {
    results.replaceChildren();
    for (const r of rows) {
      if (sectionFilter.value && r.sectionId !== sectionFilter.value) continue;
      if(filter.value && String(r.active)!==filter.value)continue;
      const title = r.nameAr || r.title || r.name || 'VIP ' + r.level;
      const date = (t) => new Date(t).toLocaleString('ar');
      let detail =
        k === 'reports'
          ? [r.roomId, r.reason, r.note, date(r.createdAt)].join('\n')
          : k === 'events'
            ? [r.description, date(r.startsAt), date(r.endsAt)].join(' · ')
            : k === 'settings'
              ? String(r.value)
              : [
                  r.id,
                  r.active ? 'مفعّل' : 'متوقف',
                  r.priceCoins != null ? r.priceCoins + ' عملة' : '',
                  r.minVip ? 'VIP ' + r.minVip : '',
                ]
                  .filter(Boolean)
                  .join(' · ');
      const active = r.active ? 'مفعّل' : 'متوقف';
      if (k === 'banners') {
        detail = [active, r.targetUrl || r.pageTitle, 'الترتيب ' + r.sortOrder,
          r.startsAt && 'من ' + date(r.startsAt), r.endsAt && 'إلى ' + date(r.endsAt)].filter(Boolean).join(' · ');
      }
      if (k === 'notices') {
        detail = [active, r.kind === 'win' ? 'ربح ' + r.minWin + ' عملة' : r.giftName,
          'الأولوية ' + r.priority, r.assetPath].join(' · ');
      }
      if (r.sectionId) {
        const sections = k === 'gifts' ? data.giftSections : data.storeSections;
        detail += ' · ' + (sections?.find((section) => section.id === r.sectionId)?.nameAr || r.sectionId);
      }
      if (
        !(title + ' ' + detail + ' ' + (r.nameEn || ''))
          .toLowerCase()
          .includes(search.value.trim().toLowerCase())
      )
        continue;
      const card = el('article'),
        info = el('div', title);
      info.append(el('small', detail));
      card.append(info);
      if (k === 'reports') {
        for (const [status, label] of [
          ['reviewed', 'تمت المراجعة'],
          ['dismissed', 'حفظ دون إجراء'],
        ])
          card.append(
            btn(label, () =>
              modal(label + ' · ' + title, () =>
                api(routes.reports + '/' + encodeURIComponent(r.id), 'PUT', { status }),
              ),
            ),
          );
      } else if (k === 'events')
        card.append(
          btn('حذف', () => modal('حذف فعالية «' + title + '»؟', () => api('admin/events/' + r.id, 'DELETE'))),
        );
      else card.append(btn('تعديل', () => openEditor(r)));
      if (k === 'storeSections' && r.kind !== 'home') {
        card.append(btn('إضافة منتج', () => productEditor(api, { sectionId: r.id }, data), 'secondary'));
      }
      if (k === 'vip') card.append(btn('الامتيازات', () => editPerks(r, data.perkCatalog, data.levels), 'secondary'));
      results.append(card);
    }
    if (!results.childElementCount)
      results.append(el('p', search.value ? 'لا توجد نتائج مطابقة' : 'لا توجد عناصر حاليًا'));
  };
  search.oninput();
}
