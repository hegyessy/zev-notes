import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio Live keeps the draft in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const p = await browser.newPage({ viewport: { width: 1024, height: 880 } });
      p.setDefaultTimeout(7000);
      await p.goto(base + '/login');
      await p.getByLabel('Username').fill('owner');
      await p.getByLabel('Password').fill('Only for testing å owner');
      await p.keyboard.press('Enter');
      await p.waitForURL(base + '/');
      let writes = 0, events = 0, fallback = 0;
      p.on('request', (r) => {
        if (r.method() !== 'POST') return;
        if (r.headers()['x-zev-live']) {
          if (r.postDataJSON().op === 'event') events++;
        } else if (r.url().endsWith('/preview')) fallback++;
        else if (!r.url().endsWith('/current')) writes++;
      });
      const body = p.locator('#body');
      const preview = p.locator('#preview');
      const split = p.getByRole('button', { name: 'Split' });
      const connected = p.locator('#formatter [data-zev-state="connected"]');
      await p.goto(base + '/new');
      await connected.waitFor({ state: 'attached' });
      await split.focus();
      await p.keyboard.press('Enter');
      await body.focus();
      await p.keyboard.type('## Window seat');
      await body.evaluate((e: HTMLTextAreaElement) => e.setSelectionRange(3, 9));
      await preview.getByRole('heading', { name: 'Window seat' }).waitFor();
      assert(events > 0);
      assertEquals([writes, fallback], [0, 0]);
      assertEquals(
        await body.evaluate((
          e: HTMLTextAreaElement,
        ) => [document.activeElement === e, e.selectionStart, e.selectionEnd]),
        [true, 3, 9],
      );
      const before = events;
      await body.dispatchEvent('compositionstart');
      await body.evaluate((e: HTMLTextAreaElement) => {
        e.value = '## 海';
        e.dispatchEvent(new InputEvent('input', { bubbles: true, isComposing: true }));
      });
      await p.waitForTimeout(400);
      assertEquals(events, before);
      await body.dispatchEvent('compositionend');
      await preview.getByText('海').waitFor();
      const hold = Promise.withResolvers<void>();
      const sent = Promise.withResolvers<void>();
      await p.route('**/new', async (route) => {
        sent.resolve();
        await hold.promise;
        await route.continue();
      }, { times: 1 });
      await body.fill('## Older');
      assert(await Promise.race([sent.promise.then(() => true), p.waitForTimeout(3000).then(() => false)]));
      await body.fill('## Latest\n\n**Draft** <script>text</script>');
      await preview.evaluate((el) => {
        new MutationObserver(() => {
          if (el.textContent?.includes('Older')) el.setAttribute('data-stale', 'yes');
        }).observe(el, { subtree: true, childList: true });
      });
      hold.resolve();
      await preview.locator('strong').waitFor();
      assertEquals(await preview.getAttribute('data-stale'), null);
      assertEquals(await preview.locator('script').count(), 0);
      assertEquals(fallback, 0);
      await body.fill(
        '## On the water\n\nA **quiet morning** on the ferry.\n\n- [x] Window seat\n- [ ] Sketch the harbour',
      );
      await preview.getByText('On the water').waitFor();
      const shots = Deno.env.get('FOLIO_SHOTS');
      if (shots && engine.name() === 'chromium') await p.screenshot({ path: shots + '/live-1024.png' });
      await p.setViewportSize({ width: 390, height: 840 });
      await split.waitFor({ state: 'hidden' });
      await p.route(
        '**/new',
        (route) => route.request().method() === 'GET' ? route.continue() : route.abort(),
      );

      await body.fill('**Fallback**');
      await p.getByRole('button', { name: 'Preview' }).click();
      await preview.getByText('Fallback').waitFor();
      assert(fallback > 0);
      await p.getByRole('button', { name: 'Editor' }).click();
      assertEquals(await body.inputValue(), '**Fallback**');
      assertEquals(writes, 0);
      await p.unroute('**/new');
      await connected.waitFor({ state: 'attached' });
      const recovered = events;
      const priorFallback = fallback;
      await body.fill('## Back aboard');
      await p.getByRole('button', { name: 'Preview' }).click();
      await preview.getByRole('heading', { name: 'Back aboard' }).waitFor();
      assert(events > recovered);
      assertEquals(fallback, priorFallback);
      const beforeSave = events;
      if (shots && engine.name() === 'chromium') await p.screenshot({ path: shots + '/live-390.png' });
      assertEquals(writes, 0);
      await p.locator('#title').fill('Crossing');
      await p.getByText('Saved', { exact: true }).waitFor();
      assertEquals(writes, 1);
      await p.getByRole('button', { name: 'Editor' }).click();
      await body.fill('## Last crossing');
      await p.getByRole('button', { name: 'Preview' }).click();
      await preview.getByRole('heading', { name: 'Last crossing' }).waitFor();
      assert(events > beforeSave);
      assertEquals(fallback, priorFallback);
      await p.getByText('Saved', { exact: true }).waitFor();
      assertEquals(writes, 2);
      await p.goto(p.url().slice(0, -5));
      await p.getByText('Last crossing').waitFor();
      await p.getByText('Delete…').click();
      await p.getByRole('button', { name: 'Delete note' }).click();
      await p.waitForURL(base + '/');
    } finally {
      await browser.close();
    }
  });
}
