// Compare database targets, ignoring credentials and connection settings.
// DNS aliases still require independent verification by the operator.
function target(raw: string) {
  const url = new URL(raw);
  const host = decodeURIComponent(url.hostname).toLowerCase().replace(/\.$/, '');
  const db = decodeURIComponent(url.pathname.slice(1));
  if (!['postgres:', 'postgresql:'].includes(url.protocol) ||
      !/^[a-z0-9.-]+$/.test(host) || !/^[\w.-]+$/.test(db) ||
      url.hash || raw.includes('\\')) return null;
  for (const key of url.searchParams.keys()) {
    if (!['sslmode','application_name','connect_timeout','channel_binding'].includes(key)) return null;
  }
  return host + '/' + db;
}

export function previewDatabase(env: NodeJS.ProcessEnv) {
  if (env.VERCEL_ENV !== 'preview' || env.VERCEL_GIT_COMMIT_REF !== 'feature/voiceup-console') return;
  const candidate = env.CONSOLE_TEST_DATABASE_URL?.trim();
  if (!candidate) return;
  try {
    const test = target(candidate);
    if (!test) return;
    if (env.DATABASE_URL) {
      const existing = target(env.DATABASE_URL);
      if (!existing || existing === test) return;
    }
    return candidate;
  } catch {
    return;
  }
}
