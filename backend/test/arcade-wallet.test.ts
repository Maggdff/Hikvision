import { describe, expect, it, vi } from 'vitest';
import { ArcadeWallet } from '../src/arcade/wallet.js';

const trustedSession = { uid:'alice', gameId:'wheel', origin:'https://games.example.org', version:'1' };

describe('arcade view of existing COIN', () => {
  it('gets the same balance using only the server session identity', async () => {
    const economy = {getBalance:vi.fn(async () => 125)};
    const wallet = new ArcadeWallet(economy);
    expect(await wallet.balance(trustedSession)).toEqual({currency:'COIN',balance:125});
    expect(economy.getBalance).toHaveBeenCalledExactlyOnceWith('alice');
  });
  it('does not query a missing identity', async () => {
    const economy = {getBalance:vi.fn(async () => 125)};
    await expect(new ArcadeWallet(economy).balance({...trustedSession,uid:''})).rejects.toMatchObject({code:'unauthenticated'});
    expect(economy.getBalance).not.toHaveBeenCalled();
  });
});
