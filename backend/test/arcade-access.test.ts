import { describe, expect, it, vi } from 'vitest';
import type { GameService } from '../src/games/service.js';
import { ArcadeAccess, COIN_ARCADE_CONTEXT, SS_COOKIE } from '../src/arcade/access.js';
const origin='https://arcade.example.test';
const contextId='74603a4c-ea35-4a05-99c5-ec59efaf37df';
const release={slug:'wheel',kind:'wheel',version:'1.0',entryPath:'index.html'};
function fixture() {
  const store={release:vi.fn(async()=>release),issueSession:vi.fn(async(_digest:string)=>{}),findSession:vi.fn(),removeSession:vi.fn()};
  const grants={issue:vi.fn(async()=>({token:'native-grant',expiresAt:80000})),redeem:vi.fn()};
  const games={get:vi.fn(async()=>({lobbyPlayers:['p1'],kind:'wheel',status:'playing'})),action:vi.fn(async()=>({kind:'wheel'}))};
  const access = new ArcadeAccess(store,grants,games as unknown as Pick<GameService,'get'|'action'>,()=>origin);
  return {access,store,grants,games};
}
describe('arcade authenticated gateway',()=>{
  it('issues only for the authenticated match participant, pinned to configured HTTPS',async()=>{
    const f=fixture();
    expect(await f.access.launch('p1',{slug:'wheel',version:'1.0',contextId})).toEqual({
      gameId:'wheel',version:'1.0',grant:'native-grant',origin,entryPath:'/g/wheel/1.0/index.html'
    });
    expect(f.grants.issue).toHaveBeenCalledWith({uid:'p1',gameId:'wheel',version:'1.0',contextId,origin});
    await expect(f.access.launch('not-player',{slug:'wheel',version:'1.0',contextId})).rejects.toMatchObject({code:'game_not_found'});
    await expect(f.access.launch('p1',{slug:'cat',version:'1.0',contextId})).rejects.toMatchObject({code:'game_not_found'});
  });
  it('binds token exchange to the request server origin and the grant scope',async()=>{
    const f=fixture();
    const form={slug:'wheel',version:'1.0',grant:'grant'};
    await expect(f.access.exchange('https://other.example.test',form)).rejects.toMatchObject({code:'game_not_found'});
    expect(f.grants.redeem).not.toHaveBeenCalled();
    f.grants.redeem.mockResolvedValue({uid:'p1',gameId:'wheel',origin,version:'1.0',contextId});
    const got=await f.access.exchange(origin,form);
    expect(got.entryPath).toEqual('/g/wheel/1.0/index.html');
    expect(got.token).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(f.store.issueSession.mock.calls[0]?.[0]).not.toBe(got.token);
  });
  it('revalidates membership and rejects stale/different registry releases and unlisted actions',async()=>{
    const f=fixture();
    const scope={uid:'p1',gameId:'wheel',origin,version:'1.0',contextId};
    await expect(f.access.action(scope,{type:'end',version:1})).rejects.toMatchObject({code:'invalid_action'});
    await expect(f.access.action(scope,{type:'spin',version:1})).resolves.toEqual({kind:'wheel'});
    expect(f.games.action).toHaveBeenCalledExactlyOnceWith('p1',contextId,{type:'spin',version:1},{requiredKind:'wheel'});
    f.store.release.mockResolvedValue(null as unknown as typeof release);
    await expect(f.access.snapshot(scope)).rejects.toMatchObject({code:'game_not_found'});
  });
});

it('coin sessions require a coin release on its own origin and never authorize a match action', async () => {
  const f=fixture();
  const coin=new ArcadeAccess(f.store,f.grants,f.games as unknown as Pick<GameService,'get'|'action'>,()=>origin,new Set(['wheel']));
  const launch={slug:'wheel',version:'1.0',contextId:COIN_ARCADE_CONTEXT};
  await expect(coin.launch('p1',launch)).rejects.toMatchObject({code:'game_not_found'});
  f.store.release.mockResolvedValue({...release,entryPath:'coin.html'});
  await expect(coin.launch('p1',launch)).resolves.toMatchObject({entryPath:'/g/wheel/1.0/coin.html'});
  const session={contextId:COIN_ARCADE_CONTEXT,origin,uid:'p1',gameId:'wheel',version:'1.0'};
  f.store.findSession.mockResolvedValue(session);
  const cookie=SS_COOKIE+'='+'A'.repeat(43);
  await expect(coin.coinSession(cookie,origin)).resolves.toEqual(session);
  await expect(coin.coinSession(cookie,'https://other.example.test')).rejects.toMatchObject({code:'arcade_session_required'});
  await expect(coin.action(session,{type:'spin',version:1})).rejects.toMatchObject({code:'game_not_found'});
  expect(f.games.get).not.toHaveBeenCalled();
});
