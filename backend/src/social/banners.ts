import type pg from 'pg';
import { badRequest, notFound } from '../errors.js';

type BannerRow = {
  id: string;
  title: string;
  subtitle: string | null;
  image_path: string | null;
  page_title: string;
  page_body: string;
  page_image_path: string | null;
  art: string;
  active: boolean;
  sort_order: number;
  starts_at: Date | null;
  ends_at: Date | null;
  updated_at: Date;
  target_url: string | null;
};

const published = 'active AND (starts_at IS NULL OR starts_at <= now()) AND (ends_at IS NULL OR ends_at > now())';

function text(value: unknown, field: string, max: number, required = false): string {
  if (value == null && !required) return '';
  if (typeof value !== 'string') throw badRequest('invalid_' + field);
  const result = value.trim();
  if (result.length > max || (required && !result)) throw badRequest('invalid_' + field);
  return result;
}

function externalUrl(input: unknown): string | null {
  const value = text(input, 'banner_target', 2000);
  if (!value) return null;
  try {
    const url = new URL(value);
    if (url.protocol === 'https:' && url.hostname && !url.username && !url.password && url.href.length <= 2000) {
      return url.href;
    }
  } catch {
    // Report malformed URLs and unsupported schemes as a validation error.
  }
  throw badRequest('invalid_banner_target');
}

function imagePath(value: unknown): string | null {
  const path = text(value, 'banner_image', 400);
  if (!path) return null;
  if (/^[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.-]+)*$/.test(path) && !path.includes('..')) {
    return path;
  }
  try {
    const url = new URL(path);
    if (url.protocol === 'https:' && url.hostname && !url.username && !url.password) {
      return url.href;
    }
  } catch {
    // An invalid URL is handled alongside unsupported schemes.
  }
  throw badRequest('invalid_banner_image');
}

function instant(value: unknown): Date | null {
  if (value == null || value === '') return null;
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}T.+(?:Z|[+-]\d{2}:\d{2})$/.test(value)) {
    throw badRequest('invalid_banner_dates');
  }
  const date = new Date(value);
  if (!Number.isFinite(date.getTime())) throw badRequest('invalid_banner_dates');
  return date;
}

export function bannerId(value: string): number {
  const id = Number(value);
  if (!/^\d+$/.test(value) || !Number.isSafeInteger(id) || id < 1) {
    throw badRequest('invalid_banner_id');
  }
  return id;
}

export class BannerService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly assetUrl: (path: string | null, at: Date) => string | null,
  ) {}

  private summary(row: BannerRow) {
    return {
      id: Number(row.id),
      title: row.title,
      subtitle: row.subtitle,
      art: row.art,
      targetUrl: row.target_url,
      imageUrl: this.assetUrl(row.image_path, row.updated_at),
    };
  }

  private page(row: BannerRow) {
    return {
      ...this.summary(row),
      pageTitle: row.page_title,
      pageBody: row.page_body,
      pageImageUrl: this.assetUrl(row.page_image_path, row.updated_at),
    };
  }

  private editor(row: BannerRow) {
    return {
      ...this.page(row),
      imagePath: row.image_path,
      pageImagePath: row.page_image_path,
      sortOrder: row.sort_order,
      active: row.active,
      startsAt: row.starts_at,
      endsAt: row.ends_at,
    };
  }

  async active() {
    const { rows } = await this.pool.query<BannerRow>(
      `SELECT id,title,subtitle,image_path,art,updated_at,target_url FROM banners
       WHERE ${published} ORDER BY sort_order,id LIMIT 10`);
    return rows.map((row) => this.summary(row));
  }

  async detail(id: number) {
    const { rows } = await this.pool.query<BannerRow>(
      `SELECT * FROM banners WHERE id=$1 AND ${published}`, [id]);
    if (!rows[0]) throw notFound('banner_not_found');
    return this.page(rows[0]);
  }

  async list() {
    const { rows } = await this.pool.query<BannerRow>('SELECT * FROM banners ORDER BY sort_order,id');
    return rows.map((row) => this.editor(row));
  }

  async save(id: number | null, body: Record<string, unknown>, creationKey?: string) {
    const title = text(body.title, 'banner_title', 80, true);
    const subtitle = text(body.subtitle, 'banner_subtitle', 120) || null;
    const targetUrl = externalUrl(body.targetUrl);
    const pageTitle = text(body.pageTitle, 'banner_page_title', 80, !targetUrl) || title;
    const pageBody = text(body.pageBody, 'banner_page_body', 6000);
    const image = imagePath(body.imagePath);
    const pageImage = imagePath(body.pageImagePath);
    if (!targetUrl && !pageBody && !pageImage) throw badRequest('banner_page_empty');
    const art = body.art ?? 'events';
    if (art !== 'games' && art !== 'leaders' && art !== 'events') throw badRequest('invalid_banner_art');
    const start = instant(body.startsAt);
    const end = instant(body.endsAt);
    if (start && end && end <= start) throw badRequest('invalid_banner_dates');
    const sort = body.sortOrder;
    if (typeof sort !== 'number' || !Number.isInteger(sort) || Math.abs(sort) > 10000) {
      throw badRequest('invalid_banner_sort');
    }
    if (typeof body.active !== 'boolean') throw badRequest('invalid_banner_active');
    const values = [title, subtitle, image, pageTitle, pageBody, pageImage, art, sort, body.active, start, end, targetUrl];
    const { rows } = id == null
      ? await this.pool.query<BannerRow>(
          `INSERT INTO banners(title,subtitle,image_path,page_title,page_body,page_image_path,art,sort_order,active,starts_at,ends_at,target_url,creation_key)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
           ON CONFLICT (creation_key) DO UPDATE SET creation_key=EXCLUDED.creation_key
           RETURNING *`, [...values, creationKey ?? null])
      : await this.pool.query<BannerRow>(
          `UPDATE banners SET title=$1,subtitle=$2,image_path=$3,page_title=$4,page_body=$5,page_image_path=$6,
             art=$7,sort_order=$8,active=$9,starts_at=$10,ends_at=$11,target_url=$12,updated_at=now() WHERE id=$13 RETURNING *`,
          [...values, id]);
    if (!rows[0]) throw notFound('banner_not_found');
    return this.editor(rows[0]);
  }
}
