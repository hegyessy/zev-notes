import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio notebook without scripts in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      for (const width of [1280, 390]) {
        const page = await browser.newPage({ javaScriptEnabled: false, viewport: { width, height: 800 } });
        const tab = engine.name() === 'webkit' && Deno.build.os === 'darwin' ? 'Alt+Tab' : 'Tab';
        await page.goto(base);
        assertEquals(await page.locator('li').count(), 3);
        await page.keyboard.press(tab);
        await page.keyboard.press(tab);
        await page.keyboard.press('Enter');
        await page.waitForURL(base + '/notes/ferry');
        assert((await page.locator('article').innerText()).includes('camera & a notebook'));
        await page.locator('.back').click();
        await page.getByRole('link', { name: /A study in blue/ }).click();
        assert((await page.locator('article p').innerText()).includes('hull.\n\nMix ultramarine'));
        await page.locator('.back').click();
        await page.getByRole('link', { name: /Lemons & jasmine/ }).click();
        await page.reload();
        assertEquals(await page.locator('h1').innerText(), 'Lemons & jasmine');
        await page.locator('article p').evaluate((el) => el.textContent = 'a'.repeat(300));
        assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        assertEquals((await page.goto(base + '/notes/missing'))?.status(), 404);
        await page.getByText('Go back home').click();
        await page.waitForURL(base + '/');
        await page.close();
      }
    } finally {
      await browser.close();
    }
  });
}
