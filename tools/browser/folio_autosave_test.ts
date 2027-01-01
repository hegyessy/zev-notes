import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio saves after idle in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const p = await browser.newPage({ viewport: { width: 1024, height: 900 } });
      p.setDefaultTimeout(8000);
      const title = p.locator('#title');
      const body = p.locator('#body');
      const saved = () => p.getByText('Saved', { exact: true }).waitFor();
      const capture = async (name: string) => {
        assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await p.screenshot({ path: `${shots}/${name}.png` });
        }
      };
      await p.goto(base + '/new');
      let creates = 0;
      let updates = 0;
      const received = Promise.withResolvers<void>();
      const release = Promise.withResolvers<void>();
      await p.route('**/new', async (r) => {
        if (r.request().method() === 'GET') return r.continue();
        creates++;
        const response = await r.fetch();
        received.resolve();
        await release.promise;
        await r.fulfill({ response });
      });
      p.on('request', (r) => {
        if (r.method() === 'POST' && r.url().endsWith('/edit')) updates++;
      });
      await body.fill('First line');
      await p.getByText(/Add a title/).waitFor();
      await title.fill('Evening ferry');
      await p.locator('#tags').fill('Film, ferry');
      await p.getByRole('button', { name: 'Split' }).click();
      await p.waitForTimeout(1100);
      await body.fill('## Packing list\n\n- [ ] Camera');
      await p.waitForTimeout(1100);
      assertEquals(creates, 0);
      await p.getByText('Saving…').waitFor();
      await received.promise;
      await body.fill('## Packing list\n\n- [x] Camera\n- [ ] Film');
      await body.evaluate((el: HTMLTextAreaElement) => el.setSelectionRange(4, 9));
      await p.waitForTimeout(2150);
      assertEquals([creates, updates], [1, 0]);
      release.resolve();
      await p.waitForURL(/\/notes\/[a-z0-9]+\/edit$/);
      await saved();
      assertEquals([creates, updates], [1, 1]);
      assertEquals(await body.evaluate((el: HTMLTextAreaElement) => [el.selectionStart, el.selectionEnd]), [
        4,
        9,
      ]);
      assert(await p.locator('#preview').isVisible());
      await capture('autosave-1024');
      const url = p.url().slice(0, -5);
      const other = await browser.newPage();
      await other.goto(p.url());
      assertEquals(await other.locator('#body').inputValue(), await body.inputValue());
      assertEquals(await other.locator('#tags').inputValue(), 'ferry, film');
      await other.locator('#body').fill('A change from another tab.');
      await other.getByRole('button', { name: 'Save note' }).click();
      await other.waitForURL(url);
      await p.setViewportSize({ width: 390, height: 850 });
      await body.fill('Keep my draft.');
      await p.getByText(/changed elsewhere/).waitFor();
      assertEquals(await body.inputValue(), 'Keep my draft.');
      await capture('autosave-conflict-390');
      await body.fill('Still here.');
      await p.waitForTimeout(2200);
      assertEquals(updates, 2);
      p.once('dialog', (dialog) => dialog.accept());
      await p.reload();
      assertEquals(await body.inputValue(), 'A change from another tab.');
      await other.reload();
      assertEquals(await other.locator('article p').innerText(), 'A change from another tab.');
      await other.getByText('Delete…').click();
      await other.getByRole('button', { name: 'Delete note' }).click();
      await other.waitForURL(base + '/');
      await other.goto(base + '/new');
      let attempts = 0;
      await other.route('**/new', (r) => {
        attempts++;
        return r.abort();
      });
      await other.locator('#title').fill('Connection lost');
      await other.getByText(/Save unconfirmed/).waitFor({ timeout: 8000 });
      await other.locator('#body').fill('Do not retry an uncertain create.');
      await other.waitForTimeout(2200);
      assertEquals(attempts, 1);
      assert(await other.getByRole('button', { name: 'Save note' }).isDisabled());
    } finally {
      await browser.close();
    }
  });
}

for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio serializes manual saves in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const p = await browser.newPage();
      p.setDefaultTimeout(8000);
      await p.goto(base + '/new');
      const body = p.locator('#body');
      const release = Promise.withResolvers<void>();
      let creates = 0;
      let updates = 0;
      await p.route('**/new', async (route) => {
        creates++;
        const response = await route.fetch();
        await release.promise;
        await route.fulfill({ response });
      });
      p.on('request', (r) => {
        if (r.method() === 'POST' && r.url().endsWith('/edit')) updates++;
      });
      await p.locator('#title').fill('Manual save');
      await p.getByRole('button', { name: 'Save note' }).click();
      await p.getByText('Saving…').waitFor();
      await body.fill('Typed before the response');
      await p.waitForTimeout(2150);
      assertEquals([creates, updates], [1, 0]);
      release.resolve();
      await p.getByText('Saved', { exact: true }).waitFor();
      assertEquals([creates, updates], [1, 1]);
      await body.dispatchEvent('compositionstart');
      // Firefox fill() generates its own compositionend. Keep this composition open.
      await body.evaluate((el: HTMLTextAreaElement) => {
        el.value = '雪';
        el.dispatchEvent(new InputEvent('input', { bubbles: true, isComposing: true }));
      });
      await p.getByText('Unsaved changes', { exact: true }).waitFor();
      await p.waitForTimeout(2150);
      assertEquals(updates, 1);
      await body.dispatchEvent('compositionend');
      await p.getByText('Saved', { exact: true }).waitFor();
      assertEquals(updates, 2);
      const edit = p.url();
      await p.getByRole('button', { name: 'Save note' }).click();
      await p.waitForURL(edit.slice(0, -5));
      await p.goBack();
      await p.waitForURL(edit);
      assert(await body.isEditable());
      assertEquals(await body.evaluate((el) => el.closest('[inert]')), null);
      await p.goto(edit.slice(0, -5));
      assertEquals(await p.locator('article p').innerText(), '雪');
      await p.getByText('Delete…').click();
      await p.getByRole('button', { name: 'Delete note' }).click();
      await p.waitForURL(base + '/');
    } finally {
      await browser.close();
    }
  });

  Deno.test(`Folio reports invalid fields and a refused save in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const p = await browser.newPage();
      p.setDefaultTimeout(8000);
      await p.goto(base + '/new');
      const submit = p.getByRole('button', { name: 'Save note' });
      await p.locator('#title').fill('   ');
      await submit.click();
      await p.locator('#title[aria-invalid="true"]:focus').waitFor();
      await p.locator('#title').fill('Ferry');
      await p.locator('#tags').fill('x'.repeat(33));
      await submit.click();
      await p.locator('#tags[aria-invalid="true"]:focus').waitFor();
      assertEquals(await p.locator('[aria-invalid]').count(), 1);
      assertEquals(await p.locator('#title').getAttribute('aria-describedby'), null);
      await p.route('**/new', (route) => route.fulfill({ status: 403, body: 'Forbidden' }));
      await p.locator('#tags').fill('film');
      await submit.click();
      await p.getByText(/Save refused/).waitFor();
      assert(await submit.isDisabled());
      assertEquals(await p.locator('#tags').inputValue(), 'film');
    } finally {
      await browser.close();
    }
  });
}
