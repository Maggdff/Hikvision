// Standalone, opt-in Registry console. No uploaded code is executed or served here.
const E=(tag,txt,cls)=>{const n=document.createElement(tag);if(txt!=null)n.textContent=String(txt);if(cls)n.className=cls;return n};
const B=(txt,click)=>{const b=E('button',txt,'secondary');b.type='button';b.addEventListener('click',click);return b};
function field(title,type,value){const label=E('label',title);const input=E('input');input.type=type;if(value!=null)input.value=value;input.required=true;label.append(input);return {input,label};}
const titleFor={'golden-dragon':'التنين الذهبي','lucky-fruit':'الفواكه المحظوظة','royal-gem-wheel':'عجلة الجواهر'};
const base='admin/arcade';
function packageFile(){const f=field('ملف الحزمة المعتمدة (حتى 8 MiB)','file');f.input.accept='.zip,application/zip';return f;}
function selected(input){const file=input.files?.[0];if(!file||file.size<1||file.size>8*1024*1024)throw Error('اختر ملفًا حجمه بين 1 بايت و8 MiB.');return file;}
async function sha(file){const bytes=await crypto.subtle.digest('SHA-256',await file.arrayBuffer());return Array.from(new Uint8Array(bytes),b=>b.toString(16).padStart(2,'0')).join('');}
export async function renderArcade(parent,{api,role,modal,current}) {
  const data=await api(base);if(!current())return;
  const section=E('section',null,'arcade-registry'),head=E('div',null,'arcade-head');
  head.append(E('h2','دليل ألعاب الويب'),E('p','المسودة لا تظهر للاعبين. يحتاج التفعيل إلى حزمة معتمدة ومراجعة منفصلة للإصدار.'));
  if(!data.artifactPipeline)head.append(E('p','مخزن الحزم الموثوق غير متصل: إنشاء المسودات متاح؛ الرفع والاعتماد والتفعيل مغلقة.','arcade-note'));
  const missing=data.known.filter(s=>!data.games.some(g=>g.slug===s));
  if(missing.length)head.append(B('تسجيل لعبة',()=>{
    const selector=E('select'),label=E('label','اللعبة'),title=field('عنوان العرض','text',titleFor[missing[0]]||missing[0]);
    for(const k of missing){const o=E('option',titleFor[k]||k);o.value=k;selector.append(o);}
    selector.onchange=()=>title.input.value=titleFor[selector.value]||selector.value;title.input.maxLength=120;label.append(selector);
    modal('تسجيل لعبة مخفية',()=>api(base+'/'+encodeURIComponent(selector.value)+'/register','POST',{title:title.input.value}),[label,title.label]);
  }));
  if(role==='owner')head.append(B('إضافة لعبة',()=>{
    const title=field('اسم اللعبة','text',''),slug=field('معرّف اللعبة بعد web-','text','');
    title.input.maxLength=120;slug.input.maxLength=44;slug.input.dir='ltr';slug.input.placeholder='sky-race';
    modal('إضافة لعبة ويب',()=>{
      const id=slug.input.value.trim(),name=title.input.value.trim();
      if(!name||!/^[a-z][a-z0-9]*(-[a-z0-9]+)*$/.test(id))throw Error('أدخل اسمًا ومعرّفًا بالإنجليزية مثل sky-race');
      return api(base+'/web-'+id+'/register','POST',{title:name});
    },[title.label,slug.label,E('p','تُحفظ اللعبة مخفية إلى أن تُراجع الحزمة ويُربط المحرك بعنوان معتمد. لا يتيح التسجيل الوصول إلى الرصيد.')]);
  }));
  section.append(head);
  if(!data.games.length)section.append(E('p','لا توجد ألعاب مسجلة بعد. ألعاب Flutter الحالية لم تتغير.'));
  const list=E('div',null,'arcade-grid');section.append(list);
  for(const g of data.games){
    const p=base+'/'+encodeURIComponent(g.slug),card=E('article',null,'arcade-card'),controls=E('div',null,'arcade-actions'),history=E('div',null,'arcade-history');
    const call=(body)=>api(p+'/control','POST',body);
    const confirm=(title,body)=>modal(title,()=>call(body));
    card.append(E('h3',g.title),E('p',g.slug+' · '+(g.active_version||'لا إصدار نشط')),E('p',(g.is_enabled?'مفعّلة':'متوقفة')+' · '+(g.is_visible?'ظاهرة':'مخفية')+' · ترتيب '+g.sort_order),E('small','جولات مكتملة في النظام السابق: '+g.legacy_finished),E('small','مستخدمون بجلسات ويب سارية لهذا الإصدار · '+(g.session_users??0)));
    if(g.is_enabled||g.active_version&&data.artifactPipeline)controls.append(B(g.is_enabled?'إيقاف':'تشغيل',()=>confirm(g.is_enabled?'إيقاف اللعبة؟':'تشغيل اللعبة؟',{action:'enabled',value:!g.is_enabled})));
    controls.append(B(g.is_visible?'إخفاء':'إظهار',()=>confirm(g.is_visible?'إخفاؤها من الدليل؟':'إظهارها في الدليل إذا كانت مفعلة؟',{action:'visible',value:!g.is_visible})),
      B('الترتيب',()=>{const f=field('ترتيب العرض','number',g.sort_order);f.input.min=0;f.input.max=10000;modal('ترتيب اللعبة',()=>call({action:'order',value:Number(f.input.value)}),[f.label]);}),
      B('إعدادات العرض',()=>{const ticks=['effects','sound'].map((key,i)=>{const inp=E('input'),l=E('label',['مؤثرات مرئية','صوت'][i]);inp.type='checkbox';inp.checked=g.settings?.[key]!==false;l.prepend(inp);return {key,inp,l}});modal('تفضيلات العرض الافتراضية',()=>call({action:'presentation',value:Object.fromEntries(ticks.map(x=>[x.key,x.inp.checked]))}),ticks.map(x=>x.l))}),
      B('مسودة إصدار',()=>{const version=field('رقم الإصدار','text'),entry=field('صفحة الدخول النسبية','text','index.html'),file=packageFile();version.input.maxLength=64;modal('إنشاء مسودة دون نشر',async()=>api(p+'/releases','POST',{version:version.input.value.trim(),sdkVersion:1,entryPath:entry.input.value.trim(),sha256:await sha(selected(file.input))}),[version.label,entry.label,file.label]);}));
    async function load(offset=0){
      const page=await api(p+'/releases?offset='+offset);if(!current())return;
      if(!offset)history.replaceChildren();history.querySelector('[data-more]')?.remove();
      if(!page.rows.length&&!offset)history.append(E('p','لا توجد إصدارات.'));
      for(const r of page.rows){
        const row=E('div',null,'arcade-release'),rp=p+'/releases/'+encodeURIComponent(r.version),active=r.version===g.active_version;
        row.append(E('strong',r.version+(active?' · النشط':'')),E('small',r.state==='verified'?'معتمد':'مسودة'),E('code',r.sha256.slice(0,12)+'…'));
        if(data.artifactPipeline&&r.state==='draft'){
          row.append(B('رفع الحزمة',()=>{const file=packageFile();modal('رفع إلى المخزن دون نشر',async()=>{const f=selected(file.input);if(await sha(f)!==r.sha256)throw Error('بصمة الملف لا تطابق الإصدار.');return api(rp+'/artifact','PUT',f);},[file.label]);}));
          if(role==='owner')row.append(B('مراجعة واعتماد',()=>modal('اعتماد الإصدار بعد المراجعة المستقلة؟',()=>api(rp+'/review','POST'))));
        }else if(data.artifactPipeline&&role==='owner'&&r.state==='verified'&&!active){
          row.append(B('تعيين هذا الإصدار',()=>confirm('تبديل الإصدار النشط إلى '+r.version+'؟',{action:'release',version:r.version,expected:g.active_version})));
        }
        history.append(row);
      }
      if(page.more){const more=B('المزيد',()=>load(offset+50).catch(e=>history.append(E('p',e.message))));more.dataset.more='1';history.append(more);}
    }
    controls.append(B('سجل الإصدارات',()=>load().catch(e=>history.replaceChildren(E('p',e.message)))));
    card.append(controls,history);list.append(card);
  }
  parent.append(section);
}
