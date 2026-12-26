import {build} from 'esbuild'
import {cpSync,readFileSync,writeFileSync,mkdirSync,existsSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('..',import.meta.url)))
const studios={chess:'board-games',orbit:'board-games',ludo:'tabletop-games',carrom:'tabletop-games',domino:'card-games',uno:'card-games',wheel:'wheel',cat:'cat'}
const pieces={chess:[...'kpqbnr'],ludo:['die','t'],carrom:['coin','striker'],domino:['domino'],wheel:['wheel'],'royal-gem-wheel':['royal']}
const version='0.3.0-review'
const catalog=[]
await build({entryPoints:['studio/scene.ts'],bundle:true,format:'esm',minify:true,outfile:'studio/out/scene.js',target:'es2022'})
for(const slug of [...Object.keys(studios),'golden-dragon','lucky-fruit','royal-gem-wheel']){
 const src=studios[slug]?studios[slug]+'/dist':'new-games/clients/'+slug
 const dest='review/'+slug
 mkdirSync(dest,{recursive:true})
 cpSync(src,dest,{recursive:true,filter:p=>!p.endsWith('.d.ts')})
 let html=readFileSync(src+'/index.html','utf8')
 const integrated=!!studios[slug]&&slug!=='cat'
 if(integrated){
  mkdirSync(dest+'/voiceup-arcade',{recursive:true})
  for(const f of ['transport.mjs','boot.mjs'])cpSync('browser/'+f,dest+'/voiceup-arcade/'+f)
  html=html.replace('<script type="module"', '<script type="module" src="./voiceup-arcade/boot.mjs"></script><script type="module"')
 }
 if(pieces[slug]){
  mkdirSync(dest+'/models',{recursive:true})
  for(const name of pieces[slug])cpSync('studio/models/'+name+'.glb',dest+'/models/'+name+'.glb')
  cpSync('studio/out/scene.js',dest+'/scene.js')
  html=html.replace('</html>','<script type="module" src="./scene.js"></script></html>')
  if(!html.includes('scene.js'))html+='<script type="module" src="./scene.js"></script>'
  if(slug==='royal-gem-wheel')html=html.replace('<main>','<body data-game="royal-gem-wheel"><main>')
 }
 if(slug==='chess'){
  html=html.replace('</head>','<link rel="stylesheet" href="inlay.css"></head>')
  cpSync('studio/inlay.css',dest+'/inlay.css')
 }
 writeFileSync(dest+'/index.html',html)
 const desc={slug,version,sdkVersion:1,entryPath:'index.html'}
 if(integrated)writeFileSync(dest+'/voiceup-arcade/package.json',JSON.stringify(desc))
 catalog.push({...desc,reviewOnly:true,transport:integrated?'sdk':slug==='cat'?'global-cat-fixture':'isolated-practice',models:pieces[slug]??[]})
}
writeFileSync('review/catalog.json',JSON.stringify(catalog,null,2))
