import { Buffer } from 'node:buffer';
import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

// Only run against a disposable local notebook with the journey's owner account.
Deno.test({
  name: 'Folio database checkpoint',
  ignore: !Deno.env.get('FOLIO_CHECKPOINT'),
  async fn() {
    const step = env('FOLIO_CHECKPOINT');
    assert(['prepare', 'verify', 'restored'].includes(step));
    const base = env('ZEV_TEST_BASE');
    assert(/^http:\/\/127\.0\.0\.1:\d+$/.test(base));
    const bytes = Buffer.alloc(3 * 1024 * 1024 + 17);
    for (let i = 0; i < bytes.length; i++) bytes[i] = i % 251;
    const browser = await launch(engines(['chromium'])[0]);
    try {
      const p = await browser.newPage();
      p.setDefaultTimeout(12000);
      await p.goto(base + '/login');
      await p.getByLabel('Username').fill('owner');
      await p.getByLabel('Password').fill('Only for testing å owner');
      await p.keyboard.press('Enter');
      await p.waitForURL(base + '/');
      const title = 'Folio restore exercise';
      const text = 'Meet at the pier · 雪\n\nBring a ticket.\n\\.\n\tFinal line';
      if (step === 'prepare') {
        await p.goto(base + '/new');
        await p.locator('#title').fill(title);
        await p.locator('#tags').fill('Ferry');
        await p.locator('#body').fill('Earlier sailing');
        await p.getByText('Saved', { exact: true }).waitFor();
        const saved = p.waitForResponse((r) =>
          r.url() === p.url() && r.request().postData()?.includes('autosave=yes') === true
        );
        await p.locator('#body').fill(text);
        assertEquals((await saved).status(), 200);
        await p.getByText('Saved', { exact: true }).waitFor();
        await p.locator('#pick-file').setInputFiles({
          name: 'timetable.bin',
          mimeType: 'application/octet-stream',
          buffer: bytes,
        });
        await p.getByText('Attached timetable.bin').waitFor();
        await p.goto(base + '/');
      }
      await p.getByText(title, { exact: true }).click();
      await p.waitForURL(/\/notes\/[a-z0-9]+$/);
      const note = p.url();
      const link = await p.getByRole('link', { name: 'timetable.bin' }).getAttribute('href');
      assert(link);
      const response = await p.request.get(base + link);
      assertEquals(response.status(), 200);
      assert(bytes.equals(await response.body()));
      await p.goto(note + '/history');
      assertEquals(await p.locator('.versions pre').first().textContent(), text);
      assertEquals(await p.locator('.versions details pre').first().textContent(), 'Earlier sailing');
      await p.goto(note + '/edit');
      assertEquals(await p.locator('#tags').inputValue(), 'ferry');
      if (step === 'restored') {
        await p.locator('#body').fill('Only on the restored database');
        await p.getByText('Saved', { exact: true }).waitFor();
        await p.reload();
        assertEquals(await p.locator('#body').inputValue(), 'Only on the restored database');
      }
    } finally {
      await browser.close();
    }
  },
});
