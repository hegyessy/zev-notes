import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');
const draft =
  '\n## Packing list\n\n- [x] Film\n- [ ] Small camera\n\nMeet **Ada** at the *upper deck*.\n\n> The ferry leaves at dawn.';
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio preview in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const p = await browser.newPage({ viewport: { width: 1023, height: 920 } });
      p.setDefaultTimeout(5000);
      const button = (name: string) => p.getByRole('button', { name, exact: true });
      const body = p.locator('#body');
      const html = p.locator('#preview');
      const resize = async (width: number) => {
        await p.setViewportSize({ width, height: 920 });
        assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      };
      const capture = async (name: string) => {
        if (shots && engine.name() === 'chromium') {
          await p.screenshot({ path: `${shots}/${name}.png`, fullPage: false });
        }
      };
      await p.goto(base + '/');
      const first = p.locator('main > ul > li a').first();
      assertEquals(await first.evaluate((el) => getComputedStyle(el).display), 'flex');
      await p.goto(base + '/new');
      await p.locator('#title').fill('Before the ferry');
      await body.fill(draft);
      await body.evaluate((e: HTMLTextAreaElement) => e.setSelectionRange(4, 10));
      const reverse = engine.name() === 'webkit' && Deno.build.os === 'darwin'
        ? 'Alt+Shift+Tab'
        : 'Shift+Tab';
      await p.keyboard.press(reverse);
      assert(await button('Preview').evaluate((el) => el === document.activeElement));
      assert(!await button('Split').isVisible());
      await p.keyboard.press('Enter');
      await html.locator('strong').waitFor();
      assertEquals(await html.locator('input:checked').count(), 1);
      assert(!await body.isVisible());
      await resize(390);
      await capture('preview-390');
      await button('Editor').click();
      assertEquals(await body.inputValue(), draft);
      assertEquals(await body.evaluate((e: HTMLTextAreaElement) => [e.selectionStart, e.selectionEnd]), [
        4,
        10,
      ]);
      await capture('editor-390');
      await resize(1024);
      await button('Split').click();
      await html.locator('strong').waitFor();
      assert((await body.boundingBox())!.x < (await html.boundingBox())!.x);
      await capture('split-1024');
      await resize(1280);
      await capture('split-1280');
      await p.emulateMedia({ colorScheme: 'dark' });
      await capture('split-night');
      assert(await html.isVisible());
      await body.fill(
        '## 雪\n\n<script>ignored</script>\n\n![rain](https://example.org/img) [bad](javascript:void)',
      );
      await html.getByText('雪').waitFor();
      assertEquals(await html.locator('script,img,a').count(), 0);
      assert((await html.innerText()).includes('<script>'));
      await button('Split').focus();
      await resize(1023);
      await p.locator('[value="editor"][aria-pressed="true"]').waitFor();
      assert(!await button('Split').isVisible());
      assert(await button('Editor').evaluate((el) => el === document.activeElement));
      assert(!await html.isVisible());
      await p.route('**/preview', (r) => r.abort());
      await button('Preview').click();
      await p.getByText(/Preview unavailable/).waitFor();
      assertEquals(await html.locator('pre').textContent(), await body.inputValue());
      await p.unroute('**/preview');
      await button('Editor').click();
      await body.fill(draft);
      await button('Preview').click();
      await html.locator('strong').waitFor();
      await button('Save note').click();
      await p.waitForURL(/\/notes\/[a-z0-9]+$/);
      const url = p.url();
      assertEquals(await p.locator('article strong').innerText(), 'Ada');
      await p.getByText('Edit', { exact: true }).click();
      await button('Preview').click();
      await html.locator('strong').waitFor();
      await button('Editor').click();
      assertEquals(await body.inputValue(), draft);
      await body.fill('Uncommitted text');
      await button('Preview').click();
      await html.getByText('Uncommitted text').waitFor();
      // Leave before the idle timer fires on chapters with autosave.
      p.once('dialog', (dialog) => dialog.accept());
      await p.goto(url);
      assertEquals(await p.locator('article strong').innerText(), 'Ada');
      await p.getByText('Delete…').click();
      await button('Delete note').click();
      await p.waitForURL(base + '/');
    } finally {
      await browser.close();
    }
  });
}
