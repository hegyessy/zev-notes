// Run separately against a disposable seeded Folio with the journey owner and FOLIO_FILE_MIB=32.
// Set FOLIO_TEST_CEILING=1 in the test process to opt in.
import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';
Deno.test({
  name: 'Folio attachment ceiling',
  ignore: Deno.env.get('FOLIO_TEST_CEILING') !== '1',
  async fn() {
    const base = env('ZEV_TEST_BASE');
    const browser = await launch(engines(['chromium'])[0]);
    try {
      const p = await browser.newPage();
      await p.goto(base + '/login');
      await p.getByLabel('Username').fill('owner');
      await p.getByLabel('Password').fill('Only for testing å owner');
      await p.keyboard.press('Enter');
      await p.waitForURL(base + '/');
      await p.goto(base + '/notes/ferry/edit');
      await p.getByText(/Up to 32 MiB/).waitFor();
      const result = await p.evaluate(async () => {
        const csrf = (document.querySelector('input[name=csrf]') as HTMLInputElement).value;
        const start = (size: number) =>
          fetch('/notes/ferry/files', {
            method: 'POST',
            headers: { 'x-csrf-token': csrf },
            body: new URLSearchParams({ filename: 'winter.bin', total: String(size) }),
          });
        const size = 32 * 1048576;
        const over = await start(size + 1);
        const started = await start(size);
        if (!started.ok) throw new Error('Start failed ' + started.status);
        const { token, chunk } = await started.json();
        if (chunk !== 262144) throw new Error('Unexpected chunk size');
        const url = '/notes/ferry/files/' + token;
        const post = async (path: string, body?: Blob) => {
          const response = await fetch(url + path, {
            method: 'POST',
            body,
            headers: { 'x-csrf-token': csrf },
          });
          if (!response.ok) throw new Error('post ' + path + ' failed ' + response.status);
          return response;
        };
        const bytes = new Uint8Array(chunk);
        for (let i = 0; i < size / chunk; i++) {
          bytes.fill(i);
          await post('/parts/' + (i * chunk), new Blob([bytes], { type: 'application/octet-stream' }));
        }
        await post('/finish');
        const data = new Uint8Array(await (await fetch(url)).arrayBuffer());
        const same = data.length === size && data.every((x, i) => x === Math.floor(i / chunk));
        await post('/remove');
        return { over: over.status, parts: size / chunk, same, removed: (await fetch(url)).status };
      });

      assert(result.same);
      assertEquals(result.over, 422);
      assertEquals(result.parts, 128);
      assertEquals(result.removed, 404);
    } finally {
      await browser.close();
    }
  },
});
