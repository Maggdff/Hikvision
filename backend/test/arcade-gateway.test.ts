import Fastify from 'fastify';
import WebSocket from 'ws';
import { describe, it, expect, vi } from 'vitest';
import { registerArcadeGateway } from '../src/arcade/gateway.js';
import type { ArcadeAccess } from '../src/arcade/access.js';

const origin='https://wheel.arcade.example.test';
const form='slug=wheel&version=v1&grant=sample-only';
function fixture() {
  const app=Fastify({trustProxy:true}); // test-only forwarded scheme
  const scope={uid:'p1',contextId:'context',gameId:'wheel',version:'v1',origin};
  const calls={
    exchange:vi.fn(async()=>({token:'token-only',entryPath:'/g/wheel/v1/index.html'})),
    session:vi.fn(async()=>scope),
    snapshot:vi.fn(async()=>({version:1,kind:'wheel',board:{players:[]}})),
    action:vi.fn(async()=>{}),
  };
  const wallet={balance:vi.fn(async()=>({currency:'COIN' as const,balance:125}))};
  registerArcadeGateway(app,calls as unknown as ArcadeAccess,wallet);
  return {app,calls,wallet};
}

describe('staged HTTPS game gateway',()=>{
  it('accepts the opaque Android WebView POST only for the initial scoped navigation',async()=>{
    const {app,calls}=fixture();
    try {
      const headers={host:'wheel.arcade.example.test','x-forwarded-proto':'https',
        'content-type':'application/x-www-form-urlencoded',origin:'null',
        'user-agent':'Mozilla/5.0 (Linux; Android 14; Pixel Build/AB; wv) AppleWebKit/537.36',
        'sec-fetch-mode':'navigate','sec-fetch-site':'none','sec-fetch-dest':'document'};
      const post=(extra:Record<string,string>)=>app.inject({method:'POST',url:'/arcade/session',headers:{...headers,...extra},payload:form});
      for (const extra of [{'sec-fetch-mode':'cors'},{'sec-fetch-site':'cross-site'},
        {'sec-fetch-dest':'iframe'},{referer:'https://other.example/'},
        {origin:'https://other.example'},{'user-agent':'desktop'}] as Record<string,string>[]) {
        expect((await post(extra)).statusCode).toBe(403);
      }
      expect(calls.exchange).not.toHaveBeenCalled();
      expect((await post({})).statusCode).toBe(303);
      expect(calls.exchange).toHaveBeenCalledExactlyOnceWith(origin,{slug:'wheel',version:'v1',grant:'sample-only'});
      expect((await app.inject({method:'POST',url:'/arcade/table',headers:{...headers,'content-type':'application/json'},payload:{}})).statusCode).toBe(403);
    } finally {await app.close()}
  });
  it('serves viewer-specific HTTP updates and requires same-origin actions',async()=>{
    const {app,calls}=fixture();
    const headers={host:new URL(origin).host,'x-forwarded-proto':'https'};
    const url='/arcade/table';
    try {
      const state=await app.inject({url,headers});
      expect(state.json()).toMatchObject({viewerUid:'p1',connected:true,game:{version:1}});
      expect(state.headers['cache-control']).toContain('no-store');
      const payload={type:'spin',version:1};
      for(const wrong of ['', 'https://another.vercel.app']){
        expect((await app.inject({method:'POST',url,headers:{...headers,origin:wrong},payload})).statusCode).toBe(403);
      }
      expect(calls.action).not.toHaveBeenCalled();
      expect((await app.inject({method:'POST',url,headers:{...headers,origin},payload})).statusCode).toBe(200);
      expect(calls.action).toHaveBeenCalledTimes(1);
    } finally {await app.close()}
  });
  it('accepts only the exact form and sends a scoped cookie with a same-host path',async()=>{
    const {app,calls}=fixture();
    try{
      const headers={'host':'wheel.arcade.example.test','x-forwarded-proto':'https','content-type':'application/x-www-form-urlencoded'};
      expect((await app.inject({method:'POST',url:'/arcade/session',headers:{...headers,origin:'https://not-arcade.example.test'},payload:form})).statusCode).toBe(403);
      expect((await app.inject({method:'POST',url:'/arcade/session',headers,payload:form+'&slug=orbit'})).statusCode).toBe(400);
      const ok=await app.inject({method:'POST',url:'/arcade/session',headers,payload:form});
      expect(ok.statusCode).toBe(303);
      expect(ok.headers.location).toBe('/g/wheel/v1/index.html');
      expect(ok.headers['set-cookie']).toBe('__Host-voiceup_arcade=token-only; Secure; HttpOnly; SameSite=Strict; Path=/; Max-Age=1800');
      expect(calls.exchange).toHaveBeenCalledExactlyOnceWith(origin,{slug:'wheel',version:'v1',grant:'sample-only'});
    }finally{await app.close();}
  });
  it('reads wallet COIN using only the scoped session member',async()=>{
    const {app,wallet}=fixture();
    try {
      const r=await app.inject({url:'/arcade/wallet',headers:{
        host:'wheel.arcade.example.test','x-forwarded-proto':'https',origin,
        cookie:'__Host-voiceup_arcade=test'
      }});
      expect(r.statusCode).toBe(200);
      expect(r.json()).toEqual({currency:'COIN',balance:125});
      expect(wallet.balance).toHaveBeenCalledWith(expect.objectContaining({uid:'p1'}));
    } finally { await app.close(); }
  });
  it('attaches Socket handlers and projects a snapshot before returning accepted actions',async()=>{
    const {app,calls}=fixture();
    const address=await app.listen({host:'127.0.0.1',port:0});
    const ws=new WebSocket(address.replace(/^http/,'ws')+'/arcade/socket',{
      headers:{host:'wheel.arcade.example.test','x-forwarded-proto':'https',origin,cookie:'__Host-voiceup_arcade=test'}
    });
    const receive=()=>new Promise<any>((ok,bad)=>{ws.once('message',x=>ok(JSON.parse(x.toString())));ws.once('error',bad);});
    try{
      expect(await receive()).toMatchObject({type:'snapshot',payload:{viewerUid:'p1',game:{version:1}}});
      const response=receive();
      ws.send(JSON.stringify({type:'action',id:'tap-1',action:{type:'spin',version:1}}));
      expect(await response).toEqual({type:'ack',id:'tap-1'});
      expect(calls.action).toHaveBeenCalledTimes(1);
    }finally{ws.terminate();await app.close();}
  },4000);
});
