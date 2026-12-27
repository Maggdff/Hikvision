import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { chromium } from '../node_modules/playwright-core/index.mjs';
const server = spawn(process.execPath,['studio/local.mjs'],{stdio:['ignore','pipe','inherit']});
let browser;
try {
  const [output] = await once(server.stdout,'data');
  const origin = String(output).trim();
  browser = await chromium.launch({ executablePath: process.env.ARCADE_CHROMIUM ||
    'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe' });
  const context = await browser.newContext();
  const page = await context.newPage();
  await page.goto(origin+'/g/chess/review/');
  await page.waitForFunction(() => navigator.serviceWorker.controller !== null);
  const cached = await page.evaluate(async () => {
    const asset = './models/k.glb';
    const response = await fetch(asset);
    if(!response.ok)return false;
    await response.arrayBuffer();
    return (await caches.match(new URL(asset,location.href).href))?.ok;
  });
  assert.equal(cached, true);
  await context.setOffline(true);
  assert.equal(await page.evaluate(async () => (await fetch('./models/k.glb')).ok),true);
  assert.equal(await page.evaluate(async () => {
    try { await fetch('/arcade/coin'); return true; } catch { return false; }
  }),false);
  console.log('Playwright: GLB available offline on repeat; wallet state requires network');
} finally {
  await browser?.close();
  server.kill();
}
