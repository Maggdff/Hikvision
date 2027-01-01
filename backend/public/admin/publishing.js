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

export function appearancePanel(content, api, data, banners, role) {
  if(role==='owner') patchPanel(content,api,data.navigation?.patch);
  const cards = node('div');
  cards.className = 'grid';
  const sections = [
    ['launch','إعلان الدخول','عرض مرة واحدة عند دخول التطبيق. يفتح الشحن أو صفحة إعلان منشور.'],
    ['navigation','الشريط السفلي','تخصيص الخلفية وأيقونات التبويبات الخمسة في الحالتين.'],
  ];
  for (const [id,title,hint] of sections) {
    const row = data[id] || {};
    const card = node('article');
    card.append(node('h3',title),node('p',hint));
    if (id==='launch') card.append(node('p',row.enabled ? 'مفعّل · '+(row.bannerId ? 'إعلان رقم '+row.bannerId : 'شحن') : 'متوقف'));
    const edit = node('button','تعديل');
    edit.onclick = () => {
      const {labels,add,values} = fields(row);
      function imageField(key,label) {
        const input=add(key,label+' · رابط HTTPS أو رفع صورة','url',{attrs:{dir:'ltr'}});
        const file=node('input'),preview=node('img'),status=node('small');
        file.type='file';
        file.accept='image/png,image/jpeg,image/webp';
        preview.height=48;
        preview.referrerPolicy='no-referrer';
        input.oninput=()=>{
          preview.hidden=true;
          preview.removeAttribute('src');
          if(input.value.startsWith('https://')) {
            preview.src=input.value;
            preview.hidden=false;
          }
        };
        input.oninput();
        file.onchange=async()=>{
          const f=file.files[0];
          if(!f)return;
          input.setCustomValidity('انتظر رفع الصورة');
          status.textContent='جارٍ الرفع…';
          file.disabled=true;
          try {
            if(f.size>1500000) throw Error('الحد الأقصى 1.5 ميغابايت');
            input.value=(await api('admin/appearance/upload','POST',f)).url;
            input.oninput();
            status.textContent='تم الرفع، اضغط حفظ لتطبيق الصورة';
          } catch(e) {status.textContent=e.message;file.value='';}
          finally {input.setCustomValidity('');file.disabled=false;}
        };
        input.parentElement.append(file,status,preview);
      }
      if(id==='launch'){
        add('enabled','عرض الإعلان عند الدخول','checkbox').checked=!!row.enabled;
        const items=[['','فتح لوحة الشحن'],...banners.map(b=>[String(b.id),'فتح إعلان · '+b.title])];
        if(row.bannerId && !banners.some(b=>b.id===row.bannerId))items.push([String(row.bannerId),'إعلان رقم '+row.bannerId]);
        add('bannerId','وجهة الإعلان','select',{items});
        labels.push(node('small','الإعلان المرتبط يتبع أوقات نشره. اترك الحقول فارغة لاستخدام عنوانه وصورته تلقائيًا. لإعلان الشحن أضف عنوانًا أو صورة.'));
        add('title','العنوان','text',{attrs:{maxLength:60}});
        add('description','وصف مختصر','textarea',{attrs:{maxLength:160}});
        imageField('image','صورة إعلان الدخول');
        add('button','نص الزر (اختياري)','text',{attrs:{maxLength:36}});
      }else{
        add('color','لون خلفية الشريط','color',{initial:'#ffffff'});
        imageField('background','خلفية الشريط');
        labels.push(node('small','اترك الرابط فارغًا للعودة للأيقونة الأصلية. يمكن استخدام صورة واحدة للحالتين.'));
        for(const [key,name] of Object.entries({live:'الرئيسية',explore:'استكشاف',games:'الألعاب',chat:'الرسائل',me:'أنا'})){
          imageField(key,name);
          imageField(key+'Selected',name+' عند التحديد');
        }
      }
      modal(title,()=>{
        const body=values();
        if(id==='launch'){
          body.bannerId=Number(body.bannerId)||null;
          if(body.enabled&&!body.bannerId&&!body.title&&!body.image) throw Error('أضف عنوانًا أو صورة لإعلان الشحن');
        }
        return api('admin/appearance/'+id,'PUT',body);
      },labels);
    };
    card.append(edit);
    cards.append(card);
  }
  content.append(cards);
}

function patchPanel(content, api, patch = {}) {
  const names = ['الرئيسية','استكشاف','الألعاب','الرسائل','أنا'];
  const revision = patch.revision || 0;
  const card = node('article');
  card.append(node('h3','باتشات التطبيق · الإصدار '+revision),
    node('p','تظهر التغييرات في النسخة الداعمة عند فتح التطبيق أو تحديث الشريط. روابط الويب لا تمنح صلاحية المحفظة.'));
  const draft = structuredClone(patch.items || []);
  const list = node('div');
  const {add,labels,values} = fields({});
  add('accent','لون التمييز · اتركه فارغًا لاستعادة الافتراضي','text',
    {initial:patch.accent,attrs:{placeholder:'#22CC99',pattern:'#[0-9a-fA-F]{6}',dir:'ltr'}});
  names.forEach((name,i)=>add('tab'+i,name,'text',{initial:patch.labels?.[i],attrs:{placeholder:name,maxLength:10}}));
  function button(label,action) {
    const b=node('button',label);
    b.type='button';
    b.onclick=action;
    return b;
  }
  function editor(i) {
    const f=fields(draft[i]||{});
    f.add('tab','مكان الظهور','select',{items:names.map((n,j)=>[j,n]),initial:2});
    f.add('title','اسم الصفحة أو اللعبة','text',{attrs:{required:true,maxLength:40}});
    f.add('text','محتوى الصفحة','textarea',{attrs:{maxLength:3000}});
    f.add('image','رابط صورة HTTPS','url');
    f.add('url','رابط صفحة أو لعبة HTTPS · اختياري','url');
    const box=node('dialog'), form=node('form'), error=node('output');
    form.append(node('h2','تحرير المسودة'),...f.labels,error,node('button','حفظ في المسودة'),button('إلغاء',()=>box.close()));
    form.onsubmit=e=>{
      e.preventDefault();
      const item=f.values();
      item.tab=Number(item.tab);
      if(!item.title.trim() || !(item.text.trim() || item.image || item.url) ||
        [item.image,item.url].some(x=>x && !x.startsWith('https://'))){
        error.textContent='أضف عنوانًا ومحتوى أو رابط HTTPS صالحًا';
        return;
      }
      draft[i]=item;
      box.close();
      redraw();
    };
    box.onclose=()=>box.remove();
    box.append(form);
    document.body.append(box);
    box.showModal();
  }
  function redraw(){
    list.replaceChildren();
    draft.forEach((item,i)=>{
      const row=node('article');
      row.append(node('strong',names[item.tab]+' · '+item.title),node('p',item.text),node('small',item.url),
        button('تعديل',()=>editor(i)),button('حذف من المسودة',()=>{draft.splice(i,1);redraw()}));
      list.append(row);
    });
    if(draft.length<20)list.append(button('إضافة صفحة أو لعبة ويب',()=>editor(draft.length)));
  }
  redraw();
  const panels=structuredClone(patch.windows||[]);
  const windowPanel=node('section');
  const fade=node('label','تلاشي حواف الهدايا · 0 لإيقافه، حتى 40٪ من كل طرف');
  const slider=node('input'),amount=node('strong');
  slider.name='giftFade';slider.type='range';slider.min=0;slider.max=40;
  slider.value=patch.giftFade??16;
  slider.oninput=()=>{amount.textContent=' '+slider.value+'٪'};
  slider.oninput();
  fade.append(slider,amount);
  const targets={message:'ضغط رسالة في الغرفة',seat:'ضغط مقعد مستخدم',host:'ضغط المضيف',room:'زر داخل الغرفة',nested:'نافذة داخلية تفتح من زر فقط'};
  names.forEach((name,i)=>targets['tab'+i]='زر في '+name);
  const modes={sheet:'صعود من الأسفل',dialog:'نافذة وسط الشاشة',page:'صفحة كاملة'};
  const kinds={member:'صورة العضو واسمه',text:'نص',image:'صورة',svga:'حركة SVGA',profile:'الملف الشخصي',chat:'مراسلة',link:'فتح رابط',games:'صالة الألعاب',settings:'الإعدادات',store:'المتجر',vip:'عضوية VIP',look:'مظهري',tasks:'المهام',events:'الفعاليات',family:'العائلة',friends:'طلبات الصداقة',edit:'تعديل الملف',invite:'دعوة الأصدقاء',connections:'العلاقات',diamonds:'الماس',next:'فتح نافذة أخرى',close:'إغلاق'};
  const personal=['member','profile','chat'];
  function buildWindow(index) {
    const row=structuredClone(panels[index]||{target:'message',mode:'sheet',color:'#157663',
      title:'بطاقة العضو',blocks:[{kind:'member',size:16},{kind:'chat',text:'مراسلة',size:16}]});
    const f=fields(row);
    f.add('title','عنوان النافذة أو اسم الزر','text',{attrs:{required:true,maxLength:40}});
    const target=f.add('target','مكان الفتح','select',{items:Object.entries(targets)});
    f.add('mode','طريقة العرض','select',{items:Object.entries(modes)});
    f.add('color','لون الأزرار','color');
    const dialog=node('dialog'),form=node('form'),parts=node('div'),status=node('output'),pick=node('select');
    dialog.className='patch-builder';
    pick.setAttribute('aria-label','نوع المكوّن');
    function memberTarget(){return ['message','seat','host'].includes(target.value)}
    function choices(){
      pick.replaceChildren();
      for(const [id,label] of Object.entries(kinds))
        if(memberTarget()||!personal.includes(id))pick.add(new Option(label,id));
    }
    function draw(){
      choices();
      parts.replaceChildren();
      row.blocks.forEach((b,i)=>{
        const section=node('fieldset');
        section.append(node('legend',(i+1)+' · '+kinds[b.kind]));
        const media=['image','svga'].includes(b.kind);
        const g=fields(b);
        if(!media && b.kind!=='member')g.add('text',b.kind==='text'?'المحتوى':'نص الزر',b.kind==='text'?'textarea':'text',
          {attrs:{required:true,maxLength:b.kind==='text'?1000:48}});
        if(b.kind==='next')g.add('url','النافذة التالية','select',{items:[['','اختر نافذة'],...panels.filter((p,j)=>j!==index && (memberTarget() || !['seat','message','host'].includes(p.target))).map(p=>[p.title,p.title])],attrs:{required:true}});
        if(media||b.kind==='link')g.add('url','رابط HTTPS','url',{attrs:{required:true,dir:'ltr',maxLength:2000}});
        g.add('size',media?'الارتفاع من 48 إلى 320':'حجم الخط من 12 إلى 28','number',
          {attrs:{required:true,min:media?48:12,max:media?320:28}});
        section.oninput=section.onchange=()=>Object.assign(b,g.values());
        function move(to){
          if(to<0||to>=row.blocks.length)return;
          row.blocks.splice(i,1);row.blocks.splice(to,0,b);draw();
        }
        section.append(...g.labels,button('رفع',()=>move(i-1)),button('خفض',()=>move(i+1)),
          button('حذف',()=>{row.blocks.splice(i,1);draw()}));
        parts.append(section);
      });
    }
    target.onchange=()=>{
      if(!memberTarget() && row.blocks.some(b=>personal.includes(b.kind))){
        if(!confirm('إزالة مكوّنات العضو التي لا تتوفر في هذا المكان؟')){target.value=row.target;return}
        row.blocks=row.blocks.filter(b=>!personal.includes(b.kind));
      }
      row.target=target.value;
      draw();
    };
    form.append(node('h2','تصميم ميزة'),...f.labels,parts,pick,button('إضافة مكوّن',()=>{
      if(row.blocks.length>=12){status.textContent='الحد 12 مكوّنًا';return}
      const kind=pick.value;
      row.blocks.push({kind,size:['image','svga'].includes(kind)?144:16,
        text:['member','text','image','svga'].includes(kind)?'':kinds[kind]});
      draw();
    }),status,node('button','حفظ في المسودة'),button('إلغاء',()=>dialog.close()));
    form.onsubmit=e=>{
      e.preventDefault();
      if(!row.blocks.length){status.textContent='أضف مكوّنًا واحدًا على الأقل';return}
      if(memberTarget()&&panels.some((p,i)=>i!==index && p.target===target.value)){
        status.textContent='لهذا المكان نافذة بالفعل، عدّلها أو اختر مكانًا آخر';return;
      }
      for(const b of row.blocks){
        if(['svga','image','link'].includes(b.kind)){
          try{
            const url=new URL(b.url);
            if(url.protocol!=='https:'||url.username||url.password||
              (b.kind==='svga'&&!url.pathname.toLowerCase().endsWith('.svga')))throw Error();
          }catch{status.textContent='راجع رابط '+kinds[b.kind];return}
        }
      }
      const title=f.values().title;
      if(!title||panels.some((p,i)=>i!==index&&p.title===title)){status.textContent='اختر عنوانًا فريدًا';return}
      if(panels[index])for(const p of panels)for(const b of p.blocks)
        if(b.kind==='next'&&b.url===panels[index].title)b.url=title;
      panels[index]={...f.values(),blocks:row.blocks};dialog.close();showWindows();
    };
    draw();dialog.onclose=()=>dialog.remove();dialog.append(form);document.body.append(dialog);dialog.showModal();
  }
  function showWindows(){
    windowPanel.replaceChildren(node('h3','الميزات والنوافذ'),
      node('p','تحتاج نسخة داعمة. عند النقر على عضو يبقى فتح البطاقة الأصلية متاحًا. حذف النافذة ونشر الباتش يعيد السلوك الأصلي.'));
    panels.forEach((w,i)=>{
      const box=node('fieldset');
      box.append(node('legend',w.title),node('p',targets[w.target]+' · '+modes[w.mode]),
        node('p',w.blocks.map(b=>b.text||kinds[b.kind]).join(' ← ')),
        button('تعديل الميزة',()=>buildWindow(i)),button('حذف من المسودة',()=>{if(panels.some(p=>p.blocks.some(b=>b.kind==='next'&&b.url===w.title))){alert('أزل الروابط إلى هذه النافذة أولًا');return}panels.splice(i,1);showWindows()}));
      windowPanel.append(box);
    });
    if(panels.length<16)windowPanel.append(button('إضافة ميزة أو نافذة',()=>buildWindow(panels.length)));
  }
  showWindows();

  const settings=node('details');
  settings.append(node('summary','الثيم وأسماء التبويبات'),...labels);
  card.append(settings,fade,windowPanel,list,button('معاينة ونشر',()=>{
    const v=values(), tabs=names.map((n,i)=>v['tab'+i].trim());
    const body={revision,labels:tabs,accent:v.accent.trim(),items:draft,windows:panels,giftFade:Number(slider.value)};
    modal('نشر الباتش لجميع المستخدمين',()=>api('admin/appearance/patch','PUT',body),
      [node('p',names.map((n,i)=>tabs[i]||n).join(' · ')),node('p',body.accent||'لون افتراضي'),node('p','تلاشي الهدايا '+body.giftFade+'٪'),
       ...panels.map(w=>node('p',targets[w.target]+' — '+w.title+' · '+w.blocks.map(b=>kinds[b.kind]).join('، '))),
       ...draft.map(x=>node('p',(tabs[x.tab]||names[x.tab])+' — '+x.title+' '+x.url))]);
  }));
  if(revision)card.append(button('استعادة الباتش السابق',()=>modal('استعادة النسخة السابقة للجميع',
    ()=>api('admin/appearance/patch','PUT',{revision,rollback:true}))));
  content.append(card);
}
