import {createHash} from 'node:crypto'
import {readdirSync} from 'node:fs'
import {build} from 'esbuild'
import {cpSync,readFileSync,writeFileSync,mkdirSync,existsSync,renameSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('..',import.meta.url)))
const studios={chess:'board-games',orbit:'board-games',ludo:'tabletop-games',carrom:'tabletop-games',domino:'card-games',uno:'card-games',wheel:'wheel',cat:'cat'}
const pieces={'lucky-fruit':['cherry','grapes','lemon','orange','strawberry','mango','watermelon','apple'],chess:[...'kpqbnr'],ludo:['die','t'],carrom:['coin','striker'],domino:['domino'],wheel:['wheel'],'royal-gem-wheel':['royal']}
const version='0.5.0-review'
const catalog=[]
await build({entryPoints:['studio/scene.ts'],bundle:true,format:'esm',minify:true,outfile:'studio/out/scene.js',target:'es2022'})
await build({entryPoints:['browser/round.ts'],bundle:true,format:'iife',minify:true,outfile:'studio/out/round.js',target:'es2022'})
await build({entryPoints:['studio/royal/feel.ts'],bundle:true,format:'esm',minify:true,outfile:'studio/out/feel.js',target:'es2022'})
for(const slug of [...Object.keys(studios),'golden-dragon','lucky-fruit','royal-gem-wheel']){
 const src=studios[slug]?studios[slug]+'/dist':'new-games/clients/'+slug
 const dest='review/'+slug
 if(existsSync(dest))renameSync(dest,'studio/out/'+slug+'-'+Date.now())
 mkdirSync(dest,{recursive:true})
 cpSync(src,dest,{recursive:true,filter:p=>!p.endsWith('.d.ts')})
 let html=readFileSync(src+'/index.html','utf8')
 const integrated=!!studios[slug]&&slug!=='cat'
 if(integrated){
  mkdirSync(dest+'/voiceup-arcade',{recursive:true})
  for(const f of ['transport.mjs','boot.mjs'])cpSync('browser/'+f,dest+'/voiceup-arcade/'+f)
  html=html.replace('<script type="module"', '<script type="module" src="./voiceup-arcade/boot.mjs"></script><script type="module"')
 }
 if(!integrated){
  cpSync('studio/out/round.js',dest+'/round.js')
  html=html.replace('<meta charset=', '<script src="./round.js"></script><meta charset=')
  if(slug==='cat'){
   const transport=readFileSync('cat/preview/tools/cat-global-preview/transport.js','utf8')
   writeFileSync(dest+'/cat-transport.js',transport.replace(/new WebSocket\(.*?;(?=\s*ws[.]onmessage)/s,'window.voiceUpRoundSDK.socket();'))
   html=html.replace('<meta charset=', '<script src="./cat-transport.js"></script><meta charset=')
  }else{
   const path=dest+(slug==='royal-gem-wheel'?'/app.js':'/game.js')
   let source=readFileSync(path,'utf8')
   source=source.replaceAll('await fetch(', 'await window.voiceUpRoundSDK.request(')
    .replace(/new WebSocket\([^;]+?\)(?=;)/g,'window.voiceUpRoundSDK.socket()')
   if(!source.includes('voiceUpRoundSDK.socket()')||!source.includes('voiceUpRoundSDK.request('))throw Error('transport hook missing '+slug)
   writeFileSync(path,source)
  }
 }
 if(pieces[slug]){
  mkdirSync(dest+'/models',{recursive:true})
  for(const name of pieces[slug])cpSync('studio/models/'+name+'.glb',dest+'/models/'+name+'.glb')
  cpSync('studio/out/scene.js',dest+'/scene.js')
  html=html.replace('</html>','<script type="module" src="./scene.js"></script></html>')
  if(!html.includes('scene.js'))html+='<script type="module" src="./scene.js"></script>'
  if(slug==='lucky-fruit')html=html.replace('<body','<body data-game="lucky-fruit"');if(slug==='royal-gem-wheel')html=html.replace('<main>','<body data-game="royal-gem-wheel"><main>')
 }
 if(slug==='chess'){
  html=html.replace('</head>','<link rel="stylesheet" href="inlay.css"></head>')
  cpSync('studio/inlay.css',dest+'/inlay.css')
 }
 if(['ludo','chess','domino','uno','carrom'].includes(slug)){
  const extras={carrom:['walnut'],ludo:[],chess:['marble','walnut'],domino:['felt'],uno:['sky']}
  for(const tex of extras[slug])cpSync('studio/royal/'+tex+'.webp',dest+'/'+tex+'.webp')
  cpSync('studio/royal/'+slug+'.webp',dest+'/royal.webp')
  cpSync('studio/royal/'+slug+'.wav',dest+'/touch.wav')
  cpSync('studio/royal/royal.css',dest+'/royal.css')
  cpSync('studio/out/feel.js',dest+'/feel.js')
  if(!html.includes('</head>'))html=html.replace('<body','<link rel="stylesheet" href="./royal.css"><body')
  html=html.replace('<html','<html data-table="'+slug+'"').replace('</head>','<link rel="stylesheet" href="./royal.css"></head>')+'<script type="module" src="./feel.js"></script>'
 }
 if((slug==='ludo'||slug==='carrom')&&!html.includes('royal.css'))html+='<link rel="stylesheet" href="./royal.css">'
 if(['wheel','golden-dragon','lucky-fruit','royal-gem-wheel'].includes(slug)){
  if(slug==='wheel')cpSync('../app/assets/game_covers/wheel.webp',dest+'/wheel-cover.webp')
  for(const file of ['coin.html','coin.css','coin.mjs'])cpSync('browser/'+file,dest+'/'+file)
  const coinHtml=readFileSync(dest+'/coin.html','utf8').replace('<html','<html data-coin-game="'+slug+'"')
  writeFileSync(dest+'/coin.html',coinHtml)
 }
 const cacheable = readdirSync(dest,{recursive:true,withFileTypes:true})
  .filter(entry=>entry.isFile()&&/\.(css|woff2?|png|jpe?g|webp|svg|glb|mp3|ogg|wav)$/i.test(entry.name))
  .map(entry=>(entry.parentPath+'/'+entry.name).slice(dest.length+1).replaceAll('\\','/'))
  .sort()
 const hash=createHash('sha256')
 for(const path of cacheable)hash.update(path).update(readFileSync(dest+'/'+path))
 const config={revision:hash.digest('hex').slice(0,24),files:cacheable}
 const cacheWorker=readFileSync('browser/cache-worker.js','utf8')
 writeFileSync(dest+'/asset-cache.js','self.ARCADE_CACHE='+JSON.stringify(config)+';\n'+cacheWorker)
 cpSync('browser/cache-register.mjs',dest+'/cache-register.mjs')
 html+='<script type="module" src="./cache-register.mjs"></script>'
 if(slug==='cat'){
  cpSync('browser/cat-account.js',dest+'/cat-account.js')
  writeFileSync(dest+'/coin.html',html.replace('<html','<html data-wallet="coin"')
   .replace('./cat-transport.js','./cat-account.js'))
 }
 writeFileSync(dest+'/index.html',html)
 const desc={slug,version,sdkVersion:1,entryPath:'index.html'}
 mkdirSync(dest+'/voiceup-arcade',{recursive:true})
 writeFileSync(dest+'/voiceup-arcade/package.json',JSON.stringify(desc))
 catalog.push({...desc,reviewOnly:true,transport:integrated?'sdk':slug==='cat'?'global-cat-fixture':'isolated-practice',models:pieces[slug]??[]})
}
writeFileSync('review/catalog.json',JSON.stringify(catalog,null,2))
