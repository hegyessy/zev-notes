import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');
const shared = base + '/books/owner/';

for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio membership and presence in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const ownerContext = await browser.newContext({ viewport: { width: 1280, height: 890 } });
      const leeContext = await browser.newContext({ viewport: { width: 390, height: 850 } });
      const owner = await ownerContext.newPage();
      const lee = await leeContext.newPage();
      const manage = await ownerContext.newPage();
      const mine = await leeContext.newPage();
      for (const page of [owner, lee, manage, mine]) page.setDefaultTimeout(8000);
      const capture = async (page: typeof owner, name: string) => {
        assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await page.screenshot({ path: shots + '/' + name + '.png', fullPage: true });
        }
      };
      const login = async (page: typeof owner, name: string) => {
        await page.goto(base + '/login');
        await page.getByLabel('Username').fill(name);
        await page.getByLabel('Password').fill('Only for testing å ' + name);
        await page.keyboard.press('Enter');
        await page.waitForURL(base + '/');
      };
      const here = async (page: typeof owner, names: string) => {
        await page.locator('.people').getByText('Here now · ' + names, { exact: true }).waitFor();
      };
      const click = async (page: typeof owner, name: string) => {
        await Promise.all([
          page.waitForResponse((r) =>
            r.url() === base + '/sharing' && r.request().method() === 'POST' && r.status() === 303
          ),
          page.getByRole('button', { name, exact: true }).click(),
        ]);
        await page.waitForLoadState('domcontentloaded');
      };
      await login(owner, 'owner');
      await login(lee, 'lee');
      await here(owner, 'owner');
      await mine.goto(base + '/');
      await here(mine, 'lee');
      await manage.goto(base + '/sharing');
      await manage.getByLabel('Invite a local writer').fill('lee');
      await manage.getByRole('button', { name: 'Invite' }).focus();
      await manage.keyboard.press('Enter');
      await manage.getByText(/lee · reader · Invited/).waitFor();
      await capture(manage, 'share-1280');
      assertEquals((await lee.goto(shared))?.status(), 404);
      await lee.getByRole('link', { name: 'Sharing' }).click();
      await lee.getByRole('button', { name: 'Accept' }).waitFor();
      assertEquals(
        await lee.getByRole('button', { name: 'Accept' }).getAttribute('aria-describedby'),
        'book-owner',
      );
      await capture(lee, 'invite-390');
      await click(lee, 'Accept');
      await lee.getByRole('link', { name: 'owner’s notebook' }).click();
      await here(owner, 'lee, owner');
      await here(lee, 'lee, owner');
      await here(mine, 'lee');
      await capture(lee, 'read-390');
      assertEquals(await lee.getByText('New note').count(), 0);
      await lee.getByText('Before the ferry').click();
      await lee.waitForURL(shared + 'notes/ferry');
      assertEquals(await lee.getByText('Edit', { exact: true }).count(), 0);
      assertEquals((await lee.goto(shared + 'notes/ferry/edit'))?.status(), 404);
      await here(owner, 'owner');
      await lee.goto(shared);
      await here(owner, 'lee, owner');
      await manage.reload();
      await click(manage, 'Make editor');
      await lee.locator('.people [data-zev-state="ended"]').waitFor();
      await lee.reload();
      await lee.getByText('New note').click();
      await lee.waitForURL(shared + 'new');
      await lee.locator('#formatter [data-zev-state="connected"]').waitFor({ state: 'attached' });
      await lee.locator('#title').fill('Two on deck');
      await lee.locator('#body').fill('## Waves');
      await lee.locator('#tags').fill('crossing');
      await lee.getByRole('button', { name: 'Preview' }).click();
      await lee.locator('#preview h3').waitFor();
      await lee.getByText('Saved', { exact: true }).waitFor();
      const edit = lee.url();
      assert(edit.startsWith(shared + 'notes/') && edit.endsWith('/edit'));
      await lee.goto(edit.slice(0, -5));
      assertEquals(await lee.getByText('Delete…').count(), 0);
      await lee.getByText('#crossing').click();
      await lee.waitForURL(shared + '?tag=crossing');
      await lee.getByText('Two on deck').click();
      await lee.getByText('Edit', { exact: true }).click();
      await here(lee, 'lee, owner');
      await here(mine, 'lee');
      await owner.reload();
      await here(owner, 'lee, owner');
      await capture(owner, 'present-1280');
      // Simulate Live ending before the browser runs either editor module.
      const early = await leeContext.newPage();
      early.setDefaultTimeout(8000);
      const errors: string[] = [];
      early.on('pageerror', (e) => errors.push(e.message));
      await early.route('**/static/zev-live.js', (route) =>
        route.fulfill({
          contentType: 'application/javascript',
          body: `document.querySelector('[data-zev-live]').dataset.zevState = 'ended';`,
        }));
      await early.goto(edit);
      await early.getByText(/Saving stopped/).waitFor();
      assert(await early.locator('#modes').isHidden());
      assertEquals(await early.locator('#body').inputValue(), '## Waves');
      assertEquals(errors, []);
      await early.close();
      // Let the save leave the editor, then change the role before it reaches Folio.
      const gate = Promise.withResolvers<void>();
      const held = lee.waitForRequest((r) =>
        r.url() === edit && r.postData()?.includes('autosave=yes') === true
      );
      await lee.route(edit, async (route) => {
        if (route.request().postData()?.includes('autosave=yes')) await gate.promise;
        await route.continue();
      });
      await lee.locator('#body').fill('Still in my tab');
      await lee.getByRole('button', { name: 'Preview' }).click();
      await lee.getByRole('button', { name: 'Preview' }).focus();
      const save = await held;
      try {
        await click(manage, 'Make reader');
        await lee.getByText(/Saving stopped/).waitFor();
      } finally {
        gate.resolve();
      }
      assertEquals((await save.response())?.status(), 404);
      assert(await lee.locator('#body').isVisible());
      assert(await lee.locator('#body').evaluate((el) => document.activeElement === el));
      assert(await lee.getByRole('button', { name: 'Save note' }).isDisabled());
      assertEquals(await lee.locator('#preview').innerText(), '');
      assertEquals(await lee.locator('#body').inputValue(), 'Still in my tab');
      await capture(lee, 'access-390');
      await here(owner, 'owner');
      await lee.close();
      const reader = await leeContext.newPage();
      reader.setDefaultTimeout(8000);
      await reader.goto(shared);
      await here(owner, 'lee, owner');
      const twin = await leeContext.newPage();
      await twin.goto(shared);
      await here(twin, 'lee, owner');
      await reader.close();
      await here(twin, 'lee, owner');
      await twin.close();
      await here(owner, 'owner');
      const again = await leeContext.newPage();
      again.setDefaultTimeout(8000);
      await again.goto(shared);
      await here(owner, 'lee, owner');
      await click(manage, 'Revoke');
      await again.locator('.people [data-zev-state="ended"]').waitFor();
      await here(owner, 'owner');
      assertEquals((await again.goto(shared))?.status(), 404);
      await here(mine, 'lee');
      await owner.getByText('Two on deck').click();
      assertEquals(await owner.locator('article h3').innerText(), 'Waves');
      await owner.getByText('Delete…').click();
      await owner.getByRole('button', { name: 'Delete note' }).click();
      await owner.waitForURL(base + '/');
    } finally {
      await browser.close();
    }
  });
}
