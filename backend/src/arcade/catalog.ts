import type pg from 'pg';

export const arcadeSdkVersion = 1;
type CatalogEntry = {slug: string; title: string; version: string; entryPath?: string};

/** Metadata only. A listing never grants permission to launch a game. */
export class ArcadeCatalog {
  constructor(private readonly db: Pick<pg.Pool, 'query'>) {}

  private async entries(): Promise<CatalogEntry[]> {
    const rows = (await this.db.query<CatalogEntry>(`
      SELECT g.slug, g.title, r.version, r.entry_path AS "entryPath"
      FROM arcade_games AS g
      JOIN arcade_releases AS r
        ON r.game_slug = g.slug AND r.id = g.active_release_id
      WHERE g.is_enabled AND g.is_visible
        AND r.state = 'verified' AND r.sdk_version = $1
      ORDER BY g.sort_order, g.slug
      LIMIT 128
    `, [arcadeSdkVersion])).rows;
    return rows;
  }

  async list(): Promise<CatalogEntry[]> {
    return (await this.entries()).map(({ slug, title, version }) => ({ slug, title, version }));
  }

  async enabledCoinGames(allowed: ReadonlySet<string>) {
    return (await this.entries())
      .filter(game => game.entryPath === 'coin.html' && allowed.has(game.slug))
      .map(game => game.slug);
  }
}
