export const ARCADE_SDK_VERSION = 1;
const maxBridgeMessageLength = 256;
const textControl = /[\u0000-\u001f\u007f]/u;
const unsafeUrlCharacter = /[\u0000-\u0020\u007f\\]/u;
const configuredOrigin = /^https:\/\/([a-z0-9.-]+)(?::([1-9][0-9]{0,4}))?\/?$/iu;
const urlAuthority = /^https:\/\/([^/?#]+)/iu;
const dnsHost = /^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*$/u;
const slugPattern = /^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/u;
const versionPattern = /^[A-Za-z0-9][A-Za-z0-9._-]*$/u;

const matchesEntire = (pattern: RegExp, value: string) => pattern.exec(value)?.[0] === value;
const isRecord = (value: unknown): value is Record<string, unknown> =>
  value !== null && typeof value === 'object' && !Array.isArray(value);

export type ArcadeGame = Readonly<{ slug: string; title: string; version: string }>;
export type ArcadeCatalog = Readonly<{ sdkVersion: 1; games: readonly ArcadeGame[] }>;

/** Metadata only. A catalog cannot authorize navigation or an active session. */
export function parseArcadeCatalog(value: unknown): ArcadeCatalog {
  if (!isRecord(value) || value.sdkVersion !== ARCADE_SDK_VERSION ||
      !Array.isArray(value.games) || value.games.length > 128) {
    throw new TypeError('Invalid arcade catalog');
  }

  const slugs = new Set<string>();
  const games: ArcadeGame[] = [];
  for (const game of value.games) {
    if (!isRecord(game)) throw new TypeError('Invalid arcade game');
    const { slug, title, version } = game;
    if (typeof slug !== 'string' || slug.length > 48 || !matchesEntire(slugPattern, slug) ||
        typeof title !== 'string' || [...title.trim()].length > 120 || !title.trim() || textControl.test(title) ||
        typeof version !== 'string' || version.length > 64 || !matchesEntire(versionPattern, version)) {
      throw new TypeError('Invalid arcade game');
    }
    if (slugs.has(slug)) throw new TypeError('Duplicate arcade game');
    slugs.add(slug);
    games.push(Object.freeze({ slug, title: title.trim(), version }));
  }
  return Object.freeze({ sdkVersion: ARCADE_SDK_VERSION, games: Object.freeze(games) });
}

export class ArcadeOrigin {
  readonly #value: string;
  get value(): string { return this.#value; }

  private constructor(value: string) {
    this.#value = value;
  }

  static parse(input: string): ArcadeOrigin {
    const match = configuredOrigin.exec(input);
    if (match?.[0] !== input) throw new TypeError('Expected an HTTPS arcade origin');
    const host = match[1].toLowerCase();
    const port = Number(match[2] ?? 443);
    if (!matchesEntire(dnsHost, host) || port > 65535) {
      throw new TypeError('Invalid HTTPS arcade origin');
    }
    const canonical = new URL(`https://${host}:${port}`);
    if (canonical.hostname !== host) throw new TypeError('Non-canonical HTTPS arcade origin');
    return new ArcadeOrigin(canonical.origin);
  }

  allows(url: string): boolean {
    if (unsafeUrlCharacter.test(url)) return false;
    const authority = urlAuthority.exec(url)?.[1];
    if (!authority) return false;
    try {
      return ArcadeOrigin.parse(`https://${authority}`).value === this.value &&
        new URL(url).origin === this.value;
    } catch {
      return false;
    }
  }
}

export type ArcadeBridgeEvent = 'ready' | 'close';
const isEventType = (kind: unknown): kind is ArcadeBridgeEvent => kind === 'ready' || kind === 'close';

export function encodeArcadeEvent(type: ArcadeBridgeEvent): string {
  if (!isEventType(type)) throw new TypeError('Unsupported arcade event');
  return JSON.stringify({ sdkVersion: ARCADE_SDK_VERSION, type });
}

/** Read origin and sender from the browser event, never from event.data. */
export function decodeArcadeBrowserEvent(
  event: Pick<MessageEvent<unknown>, 'isTrusted' | 'origin' | 'source' | 'data'>,
  gameOrigin: ArcadeOrigin,
  gameWindow: WindowProxy,
): ArcadeBridgeEvent | null {
  if (!event.isTrusted || event.origin !== gameOrigin.value || event.source !== gameWindow ||
      typeof event.data !== 'string' || event.data.length > maxBridgeMessageLength) return null;
  try {
    const value: unknown = JSON.parse(event.data);
    return isRecord(value) && Object.keys(value).length === 2 &&
      value.sdkVersion === ARCADE_SDK_VERSION && isEventType(value.type) ? value.type : null;
  } catch {
    return null;
  }
}

/** Browser iframe transport only; native hosts need separately verified origin metadata. */
export function postArcadeEventToParent(
  type: ArcadeBridgeEvent,
  hostOrigin: ArcadeOrigin,
  frameWindow: Pick<Window, 'parent'> = window,
): boolean {
  const { parent } = frameWindow;
  if (parent === frameWindow) return false;
  parent.postMessage(encodeArcadeEvent(type), hostOrigin.value);
  return true;
}
