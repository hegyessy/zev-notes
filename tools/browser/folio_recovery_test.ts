import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');

for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test('Folio recovers drafts and versions in ' + engine.name(), async () => {
    const browser = await launch(engine);
    try {
      const context = await browser.newContext({ viewport: { width: 1280, height: 910 } });
      context.setDefaultTimeout(9000);
      const errors: string[] = [];
      context.on('page', (page) => page.on('pageerror', (e) => errors.push(e.message)));
      let p = await context.newPage();
      const capture = async (name: string) => {
        assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await p.screenshot({ path: shots + '/' + name + '.png', fullPage: true });
        }
      };
      const press = async (selector: string) => {
        await p.locator(selector).first().focus();
        await p.keyboard.press('Enter');
      };
      await p.goto(base + '/login');
      await p.getByLabel('Username').fill('owner');
      await p.getByLabel('Password').fill('Only for testing å owner');
      await p.keyboard.press('Enter');
      await p.waitForURL(base + '/');
      await p.goto(base + '/new');
      await p.locator('#keep').check();
      let note = '';
      await p.route('**/new', async (route) => {
        if (!route.request().postData()?.includes('autosave=yes')) return await route.continue();
        const r = await route.fetch();
        assertEquals(r.status(), 200);
        note = base + '/notes/' + (await r.json()).slug;
        await route.abort();
      });
      await p.locator('#title').fill('Morning crossings');
      await p.locator('#body').fill('The first ferry leaves at seven.');
      await p.locator('#save-status').getByText(/Save unconfirmed/).waitFor();
      await p.close();
      p = await context.newPage();
      await p.goto(base + '/new');
      await press('#recover summary');
      await press('#recover button');
      await press('main button[type=submit]');
      await p.locator('#existing').waitFor();
      assertEquals(await p.locator('#existing').getAttribute('href'), new URL(note).pathname);
      await p.goto(base + '/new');
      await press('#recover summary');
      p.once('dialog', (d) => d.accept());
      await p.getByText('Discard copy').click();
      const edit = note + '/edit';
      await p.goto(edit);
      await p.locator('#keep').check();
      await context.setOffline(true);
      await p.locator('#body').fill('I will take the ferry at eight.');
      await p.locator('#local-status').getByText(/Local copy/).waitFor();
      await p.close();
      await context.setOffline(false);
      const other = await context.newPage();
      await other.goto(edit);
      await other.locator('#body').fill('Meet me at the north pier.');
      await other.getByText('Saved', { exact: true }).waitFor();
      await other.goto(note);
      p = await context.newPage();
      await p.goto(edit);
      await press('#recover summary');
      await capture('draft-1280');
      await press('#recover button');
      assertEquals(await p.locator('#body').inputValue(), 'I will take the ferry at eight.');
      assertEquals(await p.locator('#saved-body').textContent(), 'Meet me at the north pier.');
      await p.locator('#body').fill('Meet me at the north pier at eight.');
      await press('#resolve');
      await p.getByText('Saved', { exact: true }).waitFor();
      await p.goto(note);
      await p.getByText('Version history').click();
      await p.setViewportSize({ width: 390, height: 850 });
      await press('.versions summary');
      await capture('history-390');
      await other.goto(edit);
      await other.locator('#body').fill('Bring the timetable.');
      await other.getByText('Saved', { exact: true }).waitFor();
      await press('.versions button');
      await p.getByRole('alert').getByText(/Nothing restored/).waitFor();
      assertEquals(await p.locator('.versions pre').first().textContent(), 'Bring the timetable.');
      await press('.versions summary');
      await press('.versions button');
      await p.waitForURL(note);
      await p.locator('.prose').getByText('Meet me at the north pier at eight.').waitFor();
      await p.goto(edit);
      await p.locator('#keep').check();
      await p.locator('#title').fill('');
      await p.locator('#body').fill('Private scratch');
      await p.locator('#local-status').getByText('Local copy kept').waitFor();
      await other.goto(note);
      await other.getByText('Delete…').click();
      await other.getByRole('button', { name: 'Delete note' }).click();
      await other.waitForURL(base + '/');
      other.once('dialog', (d) => d.accept());
      await other.getByRole('button', { name: 'Sign out' }).click();
      await other.waitForURL(base + '/login');
      await p.locator('#body').fill('Still here');
      assertEquals(
        await other.evaluate(() => Object.keys(localStorage).filter((k) => k.startsWith('folio.draft.'))),
        [],
      );
      assertEquals(errors, []);
    } finally {
      await browser.close();
    }
  });
}
