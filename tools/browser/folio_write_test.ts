import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio edits without scripts in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      for (const width of [1280, 390]) {
        const context = await browser.newContext({
          javaScriptEnabled: false,
          viewport: { width, height: 820 },
        });
        context.setDefaultTimeout(5000);
        const p = await context.newPage();
        const capture = async (name: string) => {
          assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
          if (shots && engine.name() === 'chromium') {
            await p.screenshot({ path: `${shots}/${name}-${width}.png`, fullPage: true });
          }
        };
        await p.goto(base);
        await capture('writing');
        const tab = engine.name() === 'webkit' && Deno.build.os === 'darwin' ? 'Alt+Tab' : 'Tab';
        await p.keyboard.press(tab);
        await p.keyboard.press(tab);
        await p.keyboard.press('Enter');
        await p.waitForURL(base + '/new');
        const title = p.getByLabel('Title', { exact: true });
        const body = p.getByLabel('Note', { exact: true });
        const save = p.getByRole('button', { name: 'Save note' });
        const text = '\nAt dusk, the harbour lights came on.\n\nTomorrow, take the early boat.';
        await title.fill('   ');
        await body.fill(text);
        await save.click();
        assert((await p.getByRole('alert').innerText()).includes('title'));
        assertEquals(await body.inputValue(), text);
        await capture('invalid');
        await title.fill('The last crossing');
        await save.click();
        await p.waitForURL(/\/notes\/[a-z0-9]+$/);
        const url = p.url();
        await capture('reading');
        await p.getByText('Edit', { exact: true }).click();
        assertEquals(await body.inputValue(), text);
        await capture('editor');
        await p.emulateMedia({ colorScheme: 'dark' });
        await capture('editor-night');
        await p.emulateMedia({ colorScheme: 'light' });
        const other = await context.newPage();
        await other.goto(url + '/edit');
        await other.locator('#body').fill('A later version.');
        await other.getByRole('button', { name: 'Save note' }).click();
        await other.waitForURL(url);
        await body.fill('Another ending…');
        await save.click();
        assert((await p.getByRole('alert').innerText()).includes('changed'));
        assertEquals(await body.inputValue(), 'Another ending…');
        assertEquals(await save.count(), 0);
        await capture('conflict');
        await p.goto(url);
        assertEquals(await p.locator('article p').innerText(), 'A later version.');
        await p.getByText('Delete…').click();
        await capture('confirm');
        await p.getByText('Cancel').click();
        await p.waitForURL(url);
        await p.getByText('Delete…').click();
        await p.getByRole('button', { name: 'Delete note' }).click();
        await p.waitForURL(base + '/');
        assertEquals((await p.goto(url))?.status(), 404);
        await context.close();
      }
    } finally {
      await browser.close();
    }
  });
}
