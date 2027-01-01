import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');
for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio keeps writers apart in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
      const owner = await context.newPage();
      const lee = await browser.newPage({ javaScriptEnabled: false, viewport: { width: 390, height: 850 } });
      const capture = async (page: typeof owner, name: string) => {
        assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await page.screenshot({ path: `${shots}/${name}.png`, fullPage: true });
        }
      };
      const login = async (page: typeof owner, name: string) => {
        await page.getByLabel('Username').fill(name);
        await page.getByLabel('Password').fill('Only for testing å ' + name);
        await page.keyboard.press('Enter');
        await page.waitForURL(base + '/');
        await page.getByRole('button', { name: 'Sign out' }).waitFor();
      };
      for (const page of [owner, lee]) {
        page.setDefaultTimeout(8000);
        await page.goto(base + '/notes/ferry');
        assertEquals(page.url(), base + '/login');
        await capture(page, 'login-' + page.viewportSize()!.width);
      }
      await owner.getByLabel('Username').focus();
      await owner.keyboard.type('owner');
      await owner.keyboard.press('Tab');
      assert(await owner.getByLabel('Password').evaluate((el) => el === document.activeElement));
      await owner.keyboard.type('incorrect');
      await owner.keyboard.press('Enter');
      await owner.getByRole('alert').waitFor();
      assertEquals(await owner.locator('input[aria-describedby="rejected"]').count(), 2);
      assertEquals(await owner.getByLabel('Password').inputValue(), '');
      await login(owner, 'owner');
      await login(lee, 'lee');
      await owner.getByText('Before the ferry').waitFor();
      const legacy = Deno.env.get('FOLIO_UPGRADE');
      if (legacy) {
        await owner.getByText('A bookmark').click();
        await owner.getByText('Read this after restarting.').waitFor();
        assertEquals((await lee.goto(owner.url()))?.status(), 404);
        assertEquals((await owner.goto(base + legacy))?.status(), 200);
        assertEquals(await owner.locator('article h1').innerText(), 'Old notebook');
        assertEquals(await owner.locator('article p').innerText(), 'Keep these words.');
        assertEquals(await owner.locator('article .tag').innerText(), '#harbour');
        assertEquals((await lee.goto(base + legacy))?.status(), 404);
        await lee.goto(base + '/');
        await owner.goto(base + '/');
      }
      await lee.getByText('Your notebook is empty.').waitFor();
      await capture(owner, 'private-1280');
      await capture(lee, 'private-390');
      for (const suffix of ['', '/edit', '/delete']) {
        const response = await lee.goto(base + '/notes/ferry' + suffix);
        assertEquals(response?.status(), 404);
        assert(!(await lee.locator('body').innerText()).includes('Before the ferry'));
      }
      await lee.goto(base + '/new');
      await lee.locator('#title').fill('Ink drawing');
      await lee.locator('#body').fill('A private sketch');
      await lee.locator('#tags').fill('graphite');
      await lee.getByRole('button', { name: 'Save note' }).click();
      await lee.waitForURL(/\/notes\/[a-z0-9]+$/);
      const url = lee.url();
      await lee.getByText('A private sketch').waitFor();
      assertEquals((await owner.goto(url))?.status(), 404);
      await owner.goto(base + '/?q=sketch&tag=graphite');
      await owner.getByText(/No notes match/).waitFor();
      await owner.goto(base + '/new');
      await owner.locator('#title').fill('Afternoon light');
      await owner.locator('#body').fill('First version');
      await owner.getByText('Saved', { exact: true }).waitFor();
      const edit = owner.url();
      const other = await context.newPage();
      other.setDefaultTimeout(8000);
      await other.goto(base + '/');
      await other.getByRole('button', { name: 'Sign out' }).click();
      await other.waitForURL(base + '/login');
      await other.goBack();
      await other.waitForURL(base + '/login');
      await login(other, 'lee');
      await owner.locator('#body').fill('Keep this text');
      await owner.getByText(/Save refused|Saving stopped/).waitFor();
      assertEquals(await owner.locator('#body').inputValue(), 'Keep this text');
      await capture(owner, 'private-draft');
      assertEquals((await other.goto(edit))?.status(), 404);
      await other.goto(base + '/');
      assertEquals(await other.locator('main li').count(), 1);
      await other.getByRole('button', { name: 'Sign out' }).click();
      await other.waitForURL(base + '/login');
      await login(other, 'owner');
      await other.goto(edit.slice(0, -5));
      assertEquals(await other.locator('article p').innerText(), 'First version');
      for (const page of [other, lee]) {
        await page.getByText('Delete…').click();
        await page.getByRole('button', { name: 'Delete note' }).click();
        await page.waitForURL(base + '/');
        await page.getByRole('button', { name: 'Sign out' }).click();
        await page.waitForURL(base + '/login');
        await page.goto(base + '/');
        assertEquals(page.url(), base + '/login');
      }
    } finally {
      await browser.close();
    }
  });
}
