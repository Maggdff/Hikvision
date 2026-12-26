import { describe, expect, it, vi } from 'vitest';
import { ArcadeWheel } from '../src/arcade/wheel.js';
import type { GameService } from '../src/games/service.js';

const matchId = '3ac2134d-bc62-4077-a7ba-f9b9ec6a9fb9';
const scope = {uid:'viewer', contextId:matchId, gameId:'wheel', version:'release', origin:'https://games.example.org' };

describe('Arcade native wheel adapter', () => {
  const port = () => ({get:vi.fn(async () => ({kind:'wheel'})),action:vi.fn(async () => ({kind:'wheel'}))});
  it('reads the scoped private projection, restricted to the legacy wheel', async () => {
    const legacy = port();
    await new ArcadeWheel(legacy as unknown as GameService).snapshot(scope);
    expect(legacy.get).toHaveBeenCalledWith('viewer',matchId,{requiredKind:'wheel'});
  });
  it('accepts only a versioned spin with no winner or point writes', async () => {
    const legacy = port();
    const wheel = new ArcadeWheel(legacy as unknown as GameService);
    await expect(wheel.spin(scope,{version:4, winner:'viewer'})).rejects.toMatchObject({code:'invalid_wheel_action'});
    await expect(wheel.spin(scope,{version:-1})).rejects.toMatchObject({code:'invalid_wheel_action'});
    await wheel.spin(scope,{version:4});
    expect(legacy.action).toHaveBeenCalledTimes(1);
    expect(legacy.action).toHaveBeenCalledWith('viewer',matchId,{type:'spin',version:4},{requiredKind:'wheel'});
  });
  it('refuses missing match and other game scopes before the legacy service', async () => {
    const legacy = port();
    const wheel = new ArcadeWheel(legacy as unknown as GameService);
    await expect(wheel.snapshot({...scope,gameId:'cat'})).rejects.toMatchObject({code:'game_not_found'});
    await expect(wheel.snapshot({...scope,contextId:undefined})).rejects.toMatchObject({code:'game_not_found'});
    expect(legacy.get).not.toHaveBeenCalled();
  });
});
