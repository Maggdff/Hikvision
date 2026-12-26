import type { EconomyService } from '../economy/service.js';
import { HttpError } from '../errors.js';
import type { LaunchGrantScope } from './launch-grants.js';

/** Internal read view of the same VoiceUp COIN ledger, not an arcade wallet.
 * The caller must pass a scope recovered from a verified game session.
 * Deliberately offers no debit, payout, refill, or client-selected user.
 */
export class ArcadeWallet {
  constructor(private readonly economy: Pick<EconomyService, 'getBalance'>) {}

  async balance(scope: Pick<LaunchGrantScope, 'uid'>) {
    if (!scope.uid) throw new HttpError(401, 'unauthenticated');
    return {currency:'COIN' as const,balance:await this.economy.getBalance(scope.uid)};
  }
}
