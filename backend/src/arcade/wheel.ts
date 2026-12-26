import { badRequest, notFound } from '../errors.js';
import type { GameService } from '../games/service.js';
import type { LaunchGrantScope } from './launch-grants.js';

const matchId = /^[\da-f]{8}-[\da-f]{4}-[\da-f]{4}-[\da-f]{4}-[\da-f]{12}$/i;
const wheelOnly = { requiredKind: 'wheel' } as const;

/** Internal only: the caller must validate the scope using an authenticated game session. */
export class ArcadeWheel {
  constructor(private readonly legacy: Pick<GameService, 'get' | 'action'>) {}

  async snapshot(scope: LaunchGrantScope) {
    return this.legacy.get(scope.uid, this.match(scope), wheelOnly);
  }

  async spin(scope: LaunchGrantScope, body: unknown) {
    const id = this.match(scope);
    if (body === null || typeof body !== 'object' || Array.isArray(body)
      || Object.keys(body).length !== 1 || !Object.hasOwn(body, 'version')) throw badRequest('invalid_wheel_action');
    const { version } = body as {version: unknown};
    if (typeof version !== 'number' || !Number.isSafeInteger(version) || version < 0) throw badRequest('invalid_wheel_action');
    return this.legacy.action(scope.uid, id, { type: 'spin', version }, wheelOnly);
  }

  private match(scope: LaunchGrantScope): string {
    if (scope.gameId !== 'wheel' || !scope.contextId || !matchId.test(scope.contextId)) throw notFound('game_not_found');
    return scope.contextId;
  }
}
