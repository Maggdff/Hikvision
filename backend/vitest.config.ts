import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    // الاختبارات التي تستخدم قاعدة البيانات تعيد إنشاء المخطط، فلا تعمل بالتوازي
    fileParallelism: false,
    ...(process.env.TEST_DATABASE_URL && { hookTimeout: 45_000, testTimeout: 20_000 }),
  },
});
