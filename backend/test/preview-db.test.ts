import { expect, test } from 'vitest';
import { previewDatabase } from '../src/preview-db.js';

const env = {
  VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'feature/voiceup-console',
  DATABASE_URL: 'postgres://app@db.example/live',
  CONSOLE_TEST_DATABASE_URL: 'postgres://tester@db.example/console?sslmode=require',
};
test('allows a separate named database on the console preview', () => {
  expect(previewDatabase(env)).toBe(env.CONSOLE_TEST_DATABASE_URL);
});
test.each(['', 'invalid', 'postgres://db.example', 'postgres://db.example/live',
  'postgresql://other:pass@DB.EXAMPLE.:5432/%6cive?sslmode=require',
  'postgres://test.example/test?host=db.example&database=live',
  'postgres://test.example/test?%64atabase=live'
])('blocks ambiguous or shared target %s', url => {
  expect(previewDatabase({...env, CONSOLE_TEST_DATABASE_URL:url})).toBeUndefined();
});
test('does not expose the console test connection to other deployments', () => {
  expect(previewDatabase({...env, VERCEL_ENV:'production'})).toBeUndefined();
  expect(previewDatabase({...env, VERCEL_GIT_COMMIT_REF:'other'})).toBeUndefined();
});
