import { afterAll, expect, it } from 'vitest';
import { buildApp } from '../src/create-app.js';

const app=buildApp();
afterAll(()=>app.close());
const media='https://raw.githubusercontent.com/Maggdff/voiceup-assets/main';

for(const [route,folder,exts] of [
  ['vip-signature-v1','frames',['svga']],
  ['vip-rides-v1','rides',['webp']],
  ['vip-rides-3d-v1','rides',['svga','webp']],
] as const){
  it('validates and redirects '+route+' to the media repository',async()=>{
    for(let i=1;i<=12;i++){
      for(const ext of exts){
        const file='vip'+String(i).padStart(2,'0')+'.'+ext;
        const res=await app.inject({method:'GET',url:'/assets/'+route+'/'+file});
        expect(res.statusCode).toBe(302);
        expect(res.headers.location).toBe(media+'/'+folder+'/'+file);
      }
    }
    for(const file of ['vip00.svga','vip13.webp','vip01.txt','vip01.svga.bak']){
      expect((await app.inject({method:'GET',url:'/assets/'+route+'/'+file})).statusCode).toBe(404);
    }
  });
}
