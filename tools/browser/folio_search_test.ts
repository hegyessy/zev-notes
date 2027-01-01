import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio search without scripts in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const p = await browser.newPage({ javaScriptEnabled: false, viewport: { width: 1280, height: 900 } });
      p.setDefaultTimeout(5000);
      const capture = async (name: string) => {
        assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await p.screenshot({ path: `${shots}/${name}.png`, fullPage: true });
        }
      };
      const ids = [];
      const term = 'Tea & 50% + 雪';
      const rows = p.locator('main > ul > li');
      const q = p.getByLabel('Search', { exact: true });
      const tag = p.getByLabel('Tag', { exact: true });
      const titles = [
        'At the dock',
        'At the dock',
        'A study in fog',
        'The crossing',
        'Contact sheet',
        'Driftwood',
        'Tide table',
        'Light on water',
        'Window seat',
        'Harbour lights',
        'Last boat home',
      ];
      for (const title of titles) {
        await p.goto(base + '/new');
        await p.locator('#title').fill(title);
        await p.locator('#tags').fill('Ferry, Film & paper, ferry');
        await p.locator('#body').fill(term);
        await p.getByRole('button', { name: 'Save note' }).click();
        await p.waitForURL(/\/notes\/[a-z0-9]+$/);
        ids.push(new URL(p.url()).pathname);
      }
      await p.getByText('Edit', { exact: true }).click();
      assertEquals(await p.locator('#tags').inputValue(), 'ferry, film & paper');
      await p.getByRole('button', { name: 'Save note' }).click();
      await p.waitForURL(base + ids[10]);
      await p.getByText('#film & paper', { exact: true }).click();
      await p.waitForURL(/\?tag=/);
      assertEquals(await tag.inputValue(), 'film & paper');
      assertEquals(await rows.count(), 10);
      await q.fill(term);
      await q.press('Enter');
      await p.waitForURL(/\?q=/);
      const first = p.url();
      assertEquals(new URL(first).searchParams.get('q'), term);
      assertEquals(await rows.first().locator('a').first().getAttribute('href'), ids[10]);
      await capture('search-1280');
      await p.setViewportSize({ width: 390, height: 820 });
      await capture('search-390');
      await p.getByText('Older →').click();
      await p.waitForURL(/older=/);
      const second = p.url();
      assertEquals(await rows.count(), 1);
      assertEquals(await rows.first().locator('a').first().getAttribute('href'), ids[0]);
      assertEquals(await q.inputValue(), term);
      assertEquals(await tag.inputValue(), 'film & paper');
      await p.goBack();
      assertEquals(p.url(), first);
      assertEquals(await rows.count(), 10);
      await p.goForward();
      assertEquals(p.url(), second);
      await p.getByText('← Newer').click();
      await p.waitForURL(/newer=/);
      assertEquals(await rows.count(), 10);
      await q.fill('Missing');
      await q.press('Enter');
      await p.getByText(/No notes match/).waitFor();
      assert(!p.url().includes('newer='));
      await capture('empty-390');
      await p.getByText('Clear filters').click();
      await p.waitForURL(base + '/');
      await p.goto(second);
      assertEquals(await rows.count(), 1);
      for (const path of ids) {
        await p.goto(base + path + '/delete');
        await p.getByRole('button', { name: 'Delete note' }).click();
        await p.waitForURL(base + '/');
      }
    } finally {
      await browser.close();
    }
  });
}
