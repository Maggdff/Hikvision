import { randomUUID } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import type { AppDeps } from './create-app.js';
import { badRequest, conflict, forbidden, HttpError } from './errors.js';

function field(value: unknown, limit: number) {
  if (value == null) return '';
  if (typeof value !== 'string' || value.trim().length > limit) throw badRequest('invalid_field');
  return value.trim();
}
function link(value: unknown) {
  const raw = field(value, 2000);
  if (!raw) return '';
  if (!URL.canParse(raw)) throw badRequest('invalid_url');
  const url = new URL(raw);
  if (url.protocol !== 'https:' || url.username || url.password) throw badRequest('invalid_url');
  return url.href;
}
function integer(value: unknown, min: number, max: number) {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < min || value > max) throw badRequest('invalid_number');
  return value;
}

// Only presentation and explicit navigation actions are configurable.
function patchWindows(raw: unknown) {
  if (!Array.isArray(raw) || raw.length > 16) throw badRequest('invalid_windows');
  const occupied = new Set<string>();
  const titles = new Set(raw.map(r=>field(r?.title,40)));
  if (titles.size!==raw.length) throw badRequest('duplicate_title');
  return raw.map(row => {
    if (!row || !Array.isArray(row.blocks) || !row.blocks.length || row.blocks.length > 12)
      throw badRequest('invalid_blocks');
    const target = field(row.target,12);
    const member = ['seat','message','host'].includes(target);
    const title = field(row.title,40);
    const color = field(row.color,7);
    if ((!member && !/^(room|nested|tab[0-4])$/.test(target)) || !title ||
        !['sheet','dialog','page'].includes(row.mode) || !/^#[0-9a-f]{6}$/i.test(color))
      throw badRequest('invalid_window');
    if (member && occupied.has(target)) throw badRequest('duplicate_trigger');
    occupied.add(target);
    const blocks = row.blocks.map((block: Record<string,unknown>) => {
      const kind = field(block?.kind,12);
      if (!['text','image','svga','link','games','settings','close','store','vip','look','tasks','events','family','friends','edit','invite','connections','diamonds','next'].includes(kind) &&
          !(member && ['member','profile','chat'].includes(kind))) throw badRequest('invalid_action');
      const media = ['image','svga'].includes(kind);
      const url = kind==='next' ? field(block.url,40) : media || kind==='link' ? link(block.url) : '';
      if(kind==='next' && (!titles.has(url) || url===title || (!member && raw.some(r=>field(r?.title,40)===url && ["message","seat","host"].includes(field(r?.target,12)))))) throw badRequest('invalid_destination');
      const text = field(block.text, kind==='text'?1000:48);
      if ((!text && !media && kind!=='member') || ((media || kind==='link') && !url) ||
          (kind==='svga' && !new URL(url).pathname.toLowerCase().endsWith('.svga')))
        throw badRequest('invalid_block');
      return {kind,text,url,size:integer(block.size,media?48:12,media?320:28)};
    });
    return {title,target,color,mode:row.mode,blocks};
  });
}

export function registerAppearance(api: FastifyInstance, deps: AppDeps) {
  const db = deps.pool;
  api.get('/appearance', async () => {
    const result = await db.query("SELECT section,config - 'previousPatch' AS config FROM app_appearance");
    return Object.fromEntries(result.rows.map(r => [r.section,r.config]));
  });
  api.post('/admin/appearance/upload', { bodyLimit: 1500000 }, async req => {
    const store = deps.photoStore;
    if (!store) throw new HttpError(503, 'storage_not_configured');
    const b = req.body;
    if (!Buffer.isBuffer(b) || b.length < 24) throw badRequest('invalid_image');
    const ext = b.subarray(0,8).toString('hex') === '89504e470d0a1a0a' ? 'png'
      : b.subarray(0,3).toString('hex') === 'ffd8ff' ? 'jpeg'
      : b.toString('ascii',0,4)==='RIFF' && b.toString('ascii',8,12)==='WEBP' ? 'webp' : null;
    if (!ext) throw badRequest('invalid_image');
    const path = 'appearance/' + randomUUID() + '.' + ext;
    const key = store.pathForWrite?.(path) ?? path;
    await store.put(key,b,'image/'+ext);
    return { url: store.publicUrl(key) };
  });
  api.put<{ Params: { id: string }; Body: Record<string,unknown> }>('/admin/appearance/:id', async req => {
    const {id} = req.params;
    const b = req.body;
    if (!b || typeof b !== 'object') throw badRequest('invalid_field');
    const config: Record<string,unknown> = {};
    if (id === 'patch') {
      if (req.staffRole !== 'owner') throw forbidden();
      const revision = integer(b.revision,0,2147483646);
      const previous = (await db.query("SELECT config FROM app_appearance WHERE section='navigation'")).rows[0]?.config ?? {};
      const old = previous.patch ?? {revision:0,items:[],labels:[]};
      if (revision !== old.revision) throw conflict('patch_changed');
      if (b.rollback === true) {
        if (!previous.previousPatch) throw conflict('no_previous_patch');
        Object.assign(config,previous.previousPatch);
      } else {
        if (!Array.isArray(b.labels) || b.labels.length!==5 || !Array.isArray(b.items) || b.items.length>20)
          throw badRequest('invalid_patch');
        config.giftFade=integer(b.giftFade ?? old.giftFade ?? 16,0,40);
        config.windows=b.windows===undefined ? old.windows ?? [] : patchWindows(b.windows);
        config.labels=b.labels.map(v=>field(v,10));
        config.accent=field(b.accent,7);
        if (config.accent && !/^#[0-9a-f]{6}$/i.test(String(config.accent))) throw badRequest('invalid_color');
        config.items=b.items.map(i=>{
          if (!i || !field(i.title,40)) throw badRequest('invalid_title');
          const url=link(i.url), text=field(i.text,3000), image=link(i.image);
          if (!url && !text && !image) throw badRequest('empty_page');
          return {title:field(i.title,40),tab:integer(i.tab,0,4),text,image,url};
        });
      }
      config.revision=revision+1;
      const saved=await db.query(`INSERT INTO app_appearance(section,config) VALUES('navigation',$1)
        ON CONFLICT(section) DO UPDATE SET config=app_appearance.config || excluded.config
        WHERE COALESCE((app_appearance.config->'patch'->>'revision')::int,0)=$2`,
        [{patch:config,previousPatch:old},revision]);
      if (!saved.rowCount) throw conflict('patch_changed');
      return {ok:true,revision:config.revision};
    }
    if (id === 'launch') {
      if (typeof b.enabled !== 'boolean') throw badRequest('invalid_field');
      Object.assign(config,{enabled:b.enabled,title:field(b.title,60),description:field(b.description,160),
        image:link(b.image),button:field(b.button,36),bannerId:b.bannerId==null ? null : integer(b.bannerId,1,Number.MAX_SAFE_INTEGER)});
      if (config.bannerId && !(await db.query('SELECT 1 FROM banners WHERE id=$1',[config.bannerId])).rowCount)
        throw badRequest('invalid_banner');
      if (b.enabled && !config.bannerId && !config.title && !config.image) throw badRequest('missing_ad');
    } else if (id === 'navigation') {
      if (typeof b.color !== 'string' || !/^#[0-9a-f]{6}$/i.test(b.color)) throw badRequest('invalid_color');
      config.color=b.color;
      config.background=link(b.background);
      for (const name of ['live','explore','games','chat','me']) {
        config[name]=link(b[name]);
        config[name+'Selected']=link(b[name+'Selected']);
      }
    } else throw badRequest('invalid_section');
    await db.query('INSERT INTO app_appearance(section,config) VALUES($1,$2) ON CONFLICT(section) DO UPDATE SET config=app_appearance.config || excluded.config',[id,config]);
    return {ok:true};
  });
  api.put<{Params:{id:string};Body:Record<string,unknown>}>('/admin/packages/:id', async req => {
    if (req.staffRole !== 'owner') throw forbidden();
    const {id} = req.params;
    const b=req.body;
    if (!b || typeof b.active !== 'boolean') throw badRequest('invalid_field');
    const product=field(b.product_id,150);
    if (!/^[a-z0-9][a-z0-9._]{0,149}$/.test(product)) throw badRequest('invalid_product');
    const values=[product,integer(b.coins,1,1000000000),integer(b.usd_cents,1,100000000),integer(b.sort_order,-10000,10000),b.active];
    try {
      const result = id === 'new'
        ? await db.query('INSERT INTO recharge_packages(product_id,coins,usd_cents,sort_order,active,id) VALUES($1,$2,$3,$4,$5,$6)',[...values,randomUUID()])
        : await db.query('UPDATE recharge_packages SET coins=$2,usd_cents=$3,sort_order=$4,active=$5 WHERE product_id=$1 AND id=$6',[...values,id]);
      if (!result.rowCount) throw conflict('package_changed');
    } catch(e) {
      if ((e as {code?:string}).code==='23505') throw conflict('duplicate_product');
      throw e;
    }
    return {ok:true};
  });
}
