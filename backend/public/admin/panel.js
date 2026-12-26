import { renderArcade } from './arcade.js';
const $ = (s) => document.querySelector(s);
const login = $('#login'),
  content = $('#content'),
  notice = $('#notice'),
  dialog = $('dialog'),
  editor = $('#editor');
const tabs = {
  home: 'نظرة عامة',
  arcade: 'ألعاب الويب',
  reports: 'بلاغات الغرف',
  gifts: 'الهدايا',
  frames: 'الإطارات',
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
setup(api, () => show(page, 'تم الحفظ'));
const routes = { reports: 'admin/room-reports', settings: 'admin/settings', vip: 'vip', events: 'events' };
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
  login.reset();
  $('output').textContent = reason;
}
$('#logout').onclick = () => logout();
async function api(path, method = 'GET', body) {
  const session = token;
  if (!session) throw Error('سجّل الدخول');
  const res = await fetch('/v1/' + path, {
    method,
    redirect: 'error',
    cache: 'no-store',
    headers: { Authorization: 'Bearer ' + token, ...(body ? { 'Content-Type': body instanceof Blob ? 'application/octet-stream' : 'application/json' } : {}) },
    body: body instanceof Blob ? body : JSON.stringify(body),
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
login.onsubmit = async (e) => {
  e.preventDefault();
  const submit = $('#login button');
  submit.disabled = true;
  $('output').textContent = 'جارٍ التحقق…';
  try {
    const config = await fetch('/api/config', { cache: 'no-store' });
    if (!config.ok) {
      const data=await config.json();
      throw Error(data.error==='database_not_configured'?'قاعدة اختبار اللوحة غير مهيأة في Vercel':'لم يكتمل إعداد Firebase في Vercel');
    }
    const { key } = await config.json();
    const res = await fetch(
      'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=' + encodeURIComponent(key),
      {
        method: 'POST',
        redirect: 'error',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email: login.elements.email.value.trim(),
          password: login.elements.password.value,
          returnSecureToken: true,
        }),
      },
    );
    let data = await res.json();
    if (data.mfaPendingCredential) {
      const factor = data.mfaInfo?.find((x) => x.totpInfo);
      if (!factor) throw Error('يلزم تسجيل تطبيق المصادقة في Firebase');
      const verificationCode = prompt('رمز تطبيق المصادقة المكوّن من ستة أرقام');
      if (!/^\d{6}$/.test(verificationCode || '')) throw Error('رمز غير صالح');
      const second = await fetch(
        'https://identitytoolkit.googleapis.com/v2/accounts/mfaSignIn:finalize?key=' +
          encodeURIComponent(key),
        {
          method: 'POST',
          redirect: 'error',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            mfaPendingCredential: data.mfaPendingCredential,
            mfaEnrollmentId: factor.mfaEnrollmentId,
            totpVerificationInfo: { verificationCode },
          }),
        },
      );
      data = await second.json();
    }
    if (!data.idToken) throw Error('تعذّر الدخول. تحقق من الحساب وإعدادات Firebase');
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
  } finally {
    login.elements.password.value = '';
    submit.disabled = false;
  }
};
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
        tile.append(el('b', rows?.length ?? (extra[key] ? '←' : 'غير متاح')));
        grid.append(tile);
      }
      content.append(grid);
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
            : data[k];
      list(k, rows, data.perkCatalog, data.assetsBaseUrl);
    }
    notice.textContent = msg;
  } catch (err) {
    if (request === rev) notice.textContent = err.message + ' · حاول التحديث';
  }
}
function list(k, rows, perks, assetsBaseUrl) {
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
  if (!routes[k] || k === 'events') tools.append(btn('إضافة +', () => edit(k, {}, rows,assetsBaseUrl)));
  content.append(tools, results);
  search.oninput = () => {
    results.replaceChildren();
    for (const r of rows) {
      if(filter.value && String(r.active)!==filter.value)continue;
      const title = r.nameAr || r.title || 'VIP ' + r.level;
      const date = (t) => new Date(t).toLocaleString('ar');
      const detail =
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
      else card.append(btn('تعديل', () => edit(k, r, rows,assetsBaseUrl)));
      if (k === 'vip') card.append(btn('الامتيازات', () => editPerks(r, perks), 'secondary'));
      results.append(card);
    }
    if (!results.childElementCount)
      results.append(el('p', search.value ? 'لا توجد نتائج مطابقة' : 'لا توجد عناصر حاليًا'));
  };
  search.oninput();
}
