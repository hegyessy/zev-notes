import { Buffer } from 'node:buffer';
import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');

for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio transfers private attachments in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const context = await browser.newContext({ viewport: { width: 1280, height: 910 } });
      const owner = await context.newPage();
      const manage = await context.newPage();
      const lee = await browser.newPage({ viewport: { width: 390, height: 850 } });
      const errors: string[] = [];
      for (const page of [owner, lee, manage]) {
        page.setDefaultTimeout(12000);
        page.on('pageerror', (e) => errors.push(e.message));
        page.on('request', (r) => {
          if (r.headers()['x-zev-live'] && (r.postDataBuffer()?.length ?? 0) > 65536) {
            errors.push('Large Live message');
          }
        });
      }
      const capture = async (p: typeof owner, name: string) => {
        assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await p.screenshot({ path: shots + '/' + name + '.png', fullPage: true });
        }
      };
      const press = async (p: typeof owner, name: string) => {
        await p.getByRole('button', { name, exact: true }).focus();
        await p.keyboard.press('Enter');
      };
      for (const [p, name] of [[owner, 'owner'], [lee, 'lee']] as const) {
        await p.goto(base + '/login');
        await p.getByLabel('Username').fill(name);
        await p.getByLabel('Password').fill('Only for testing å ' + name);
        await p.keyboard.press('Enter');
        await p.waitForURL(base + '/');
      }
      await owner.goto(base + '/new');
      const attach = owner.getByRole('button', { name: 'Attach file' });
      await attach.waitFor();
      assert(await attach.isDisabled());
      await owner.locator('#title').fill('Ferry timetable');
      await owner.locator('#body').fill('## Winter sailings');
      await owner.getByText('Saved', { exact: true }).waitFor();
      const note = owner.url().slice(0, -5);
      const shared = note.replace(base, base + '/books/owner');
      const bytes = Buffer.alloc(3 * 1024 * 1024 + 17);
      for (let i = 0; i < bytes.length; i++) bytes[i] = i % 256;
      const choose = async (p: typeof owner, name: string) => {
        const dialog = p.waitForEvent('filechooser');
        await press(p, 'Attach file');
        await (await dialog).setFiles({ name, mimeType: 'application/octet-stream', buffer: bytes });
      };
      // Lose the first acknowledgement after the server commits the file.
      let finished = 0, parts = 0;
      await owner.route('**/finish', async (route) => {
        finished++;
        if (finished === 1) {
          const response = await route.fetch();
          assertEquals(response.status(), 200);
          await route.abort();
        } else await route.continue();
      });
      // Hold the second chunk. The editor should still save independently.
      const release = Promise.withResolvers<void>();
      await owner.route('**/parts/262144', async (route) => {
        await release.promise;
        await route.abort().catch(() => {});
      }, { times: 1 });
      await choose(owner, 'Cancelled.bin');
      await owner.locator('#percent').getByText('8%', { exact: true }).waitFor();
      await owner.locator('#body').fill('## Winter sailings\n\nDaily at noon.');
      await owner.getByText('Saved', { exact: true }).waitFor();
      await capture(owner, 'transfer-1280');
      try {
        await press(owner, 'Cancel transfer');
        await owner.getByText('Transfer cancelled.').waitFor();
      } finally {
        release.resolve();
      }
      assertEquals(await owner.locator('#files a').count(), 0);

      owner.on('request', (r) => {
        if (r.url().includes('/parts/')) parts++;
      });
      const filename = 'Sailings & fares.bin';
      await choose(owner, filename);
      await owner.getByText('Attached ' + filename).waitFor();
      assert(await attach.evaluate((el) => el === document.activeElement));
      assertEquals([parts, finished], [13, 2]);
      const link = owner.getByRole('link', { name: filename });
      const path = await link.getAttribute('href');
      assert(path);
      const address = new URL(path, base).href;
      const other = address.replace(base, base + '/books/owner');
      // The second autosave can trigger a revision read during the last upload.
      // Complete a check before reload so WebKit never tears down an intercepted fetch.
      const checked = owner.waitForResponse(note + '/current');
      await owner.evaluate(() => globalThis.dispatchEvent(new Event('online')));
      const response = await checked;
      assertEquals(response.status(), 200);
      assertEquals((await response.json()).revision, await owner.locator('[name=revision]').inputValue());
      await owner.reload();
      await link.waitFor();
      assertEquals(await owner.locator('#files a').count(), 1);
      assertEquals(await owner.locator('#body').inputValue(), '## Winter sailings\n\nDaily at noon.');
      await capture(owner, 'attached-1280');
      assertEquals((await lee.request.get(other)).status(), 404);
      await manage.goto(base + '/sharing');
      await manage.getByLabel('Invite a local writer').fill('lee');
      await press(manage, 'Invite');
      await manage.getByText(/lee · reader · Invited/).waitFor();
      await lee.goto(base + '/sharing');
      await press(lee, 'Accept');
      await lee.getByRole('link', { name: 'owner’s notebook' }).waitFor();
      await lee.goto(shared);
      await lee.getByRole('link', { name: filename }).waitFor();
      assertEquals(await lee.locator('details').count(), 0);
      await capture(lee, 'download-390');
      const download = await lee.request.get(other);
      assertEquals(download.status(), 200);
      assert(download.headers()['content-disposition'].startsWith('attachment;'));
      assertEquals(download.headers()['content-type'], 'application/octet-stream');
      assert(bytes.equals(await download.body()));
      await manage.reload();
      await press(manage, 'Make editor');
      await manage.getByRole('button', { name: 'Make reader' }).waitFor();
      await lee.goto(shared + '/edit');
      const resume = Promise.withResolvers<void>();
      let pending = '';
      await lee.route('**/finish', async (route) => {
        pending = route.request().url();
        await resume.promise;
        await route.abort().catch(() => {});
      });
      await choose(lee, 'Unfinished.bin');
      await lee.getByText('Finishing Unfinished.bin').waitFor();
      try {
        await press(manage, 'Revoke');
        await lee.getByText(/Saving stopped/).waitFor();
        assert(await lee.locator('#files').isHidden());
      } finally {
        resume.resolve();
      }
      assert(pending);
      const refused = await lee.evaluate(async (url) =>
        (await fetch(url, {
          method: 'POST',
          headers: {
            'x-csrf-token': (document.querySelector('input[name=csrf]') as HTMLInputElement).value,
          },
        })).status, pending + '?check=1');
      assertEquals(refused, 404);
      assertEquals((await lee.request.get(other)).status(), 404);
      await owner.goto(note);
      assertEquals(await owner.locator('.files a').count(), 1);
      await owner.locator('.files summary').click();
      await press(owner, 'Remove file');
      await owner.locator('.files a').waitFor({ state: 'detached' });
      assertEquals((await owner.request.get(address)).status(), 404);
      await owner.getByText('Delete…').click();
      await press(owner, 'Delete note');
      await owner.waitForURL(base + '/');
      assertEquals(errors, []);
    } finally {
      await browser.close();
    }
  });
}
