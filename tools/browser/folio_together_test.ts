import { assert, assertEquals } from '@std/assert';
import { engines, env, launch } from './harness.ts';

const base = env('ZEV_TEST_BASE');
const shots = Deno.env.get('FOLIO_SHOTS');

for (const engine of engines(['chromium', 'webkit'])) {
  Deno.test(`Folio writers converge or compare in ${engine.name()}`, async () => {
    const browser = await launch(engine);
    try {
      const owner = await (await browser.newContext({ viewport: { width: 1280, height: 920 } })).newPage();
      const lee = await browser.newPage({ viewport: { width: 390, height: 850 } });
      const manage = await owner.context().newPage();
      const errors: string[] = [];
      for (const p of [owner, lee, manage]) {
        p.setDefaultTimeout(12000);
        p.on('pageerror', (e) => errors.push(e.message));
      }
      const capture = async (p: typeof owner, name: string) => {
        assert(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
        if (shots && engine.name() === 'chromium') {
          await p.screenshot({ path: shots + '/' + name + '.png', fullPage: true });
        }
      };
      const text = async (p: typeof owner, value: string) => {
        await p.waitForFunction(
          (v) => (document.querySelector('#body') as HTMLTextAreaElement)?.value === v,
          value,
        );
      };
      const saved = (p: typeof owner) => p.getByText('Saved', { exact: true }).waitFor();
      const press = async (p: typeof owner, name: string) => {
        const button = p.getByRole('button', { name, exact: true });
        await button.focus();
        await p.keyboard.press('Enter');
      };
      for (const [p, name] of [[owner, 'owner'], [lee, 'lee']] as const) {
        await p.goto(base + '/login');
        await p.getByLabel('Username').fill(name);
        await p.getByLabel('Password').fill('Only for testing å ' + name);
        await p.keyboard.press('Enter');
        await p.waitForURL(base + '/');
      }
      await manage.goto(base + '/sharing');
      await manage.getByLabel('Invite a local writer').fill('lee');
      await manage.getByLabel('Access').selectOption('editor');
      await press(manage, 'Invite');
      await manage.getByText(/lee · editor · Invited/).waitFor();
      await lee.goto(base + '/sharing');
      await press(lee, 'Accept');
      await lee.getByRole('link', { name: 'owner’s notebook' }).waitFor();
      await manage.reload();
      await owner.goto(base + '/new');
      const a = owner.locator('#body'), b = lee.locator('#body');
      await owner.locator('#title').fill('Field notes');
      await a.fill('## Pier\n\nQuiet water');
      await saved(owner);
      const edit = owner.url();
      await lee.goto(edit.replace(base, base + '/books/owner'));
      await owner.getByText('Here now · lee, owner').waitFor();
      await press(owner, 'Split');
      await owner.locator('#preview h3').waitFor();

      // Concurrent saves target different lines. Both editors must reach the same revision.
      const joined = '## East pier\n\nQuiet water at dusk';
      await Promise.all([a.fill('## East pier\n\nQuiet water'), b.fill('## Pier\n\nQuiet water at dusk')]);
      await b.evaluate((el: HTMLTextAreaElement) => el.setSelectionRange(9, 14, 'backward'));
      await Promise.all([text(owner, joined), text(lee, joined)]);
      await owner.locator('#preview').getByText('Quiet water at dusk').waitFor();
      assertEquals(
        await b.evaluate((
          el: HTMLTextAreaElement,
        ) => [
          document.activeElement === el,
          el.value.slice(el.selectionStart, el.selectionEnd),
          el.selectionDirection,
        ]),
        [true, 'Quiet', 'backward'],
      );
      await capture(owner, 'together-1280');

      // Delay a response, repeat its hint, and let a newer local save finish first.
      const start = Promise.withResolvers<void>(), release = Promise.withResolvers<void>();
      let reads = 0;
      await lee.route('**/current', async (route) => {
        reads++;
        // Ask for a full snapshot so applying a late reply would visibly undo the tags.
        const post = new URLSearchParams(route.request().postData() ?? '');
        post.delete('revision');
        const response = await route.fetch({ postData: post.toString() });
        if (reads === 1) {
          start.resolve();
          await release.promise;
        }
        await route.fulfill({ response });
      });
      await lee.evaluate(() => {
        for (let i = 0; i < 12; i++) globalThis.dispatchEvent(new Event('online'));
      });
      try {
        assert(
          await Promise.race([start.promise.then(() => true), lee.waitForTimeout(4000).then(() => false)]),
        );
        await lee.locator('#tags').focus();
        await lee.keyboard.type('boats, ');
        await saved(lee);
        assertEquals(reads, 1);
      } finally {
        release.resolve();
      }
      await owner.waitForFunction(() =>
        (document.querySelector('#tags') as HTMLInputElement).value === 'boats'
      );
      await lee.unroute('**/current');
      assertEquals(await lee.locator('#tags').inputValue(), 'boats, ');
      await lee.keyboard.type('sea');
      assertEquals(await lee.locator('#tags').inputValue(), 'boats, sea');
      await saved(lee);
      await owner.waitForFunction(() =>
        (document.querySelector('#tags') as HTMLInputElement).value === 'boats, sea'
      );

      // Keep an unfinished input method composition through the other writer's save.
      await b.evaluate((el: HTMLTextAreaElement) => {
        el.dispatchEvent(new CompositionEvent('compositionstart', { bubbles: true }));
        el.value = '## West pier\n\nQuiet water at dusk';
        el.dispatchEvent(new InputEvent('input', { bubbles: true, isComposing: true }));
      });
      await a.fill('## North pier\n\nQuiet water at dusk');
      await saved(owner);
      assertEquals(await b.inputValue(), '## West pier\n\nQuiet water at dusk');
      await b.dispatchEvent('compositionend', { bubbles: true });
      await lee.getByText('Edits overlap. Autosave paused.').waitFor();
      assertEquals(await lee.locator('#saved-body').textContent(), '## North pier\n\nQuiet water at dusk');
      assertEquals(await b.inputValue(), '## West pier\n\nQuiet water at dusk');
      await capture(lee, 'compare-390');
      await lee.setViewportSize({ width: 1280, height: 920 });
      await capture(lee, 'compare-1280');
      // A third revision must invalidate the first decision.
      await a.fill('## North pier\n\nIncoming tide');
      await saved(owner);
      await press(lee, 'Save my version');
      await lee.locator('#saved-body').getByText(/Incoming tide/).waitFor();
      assertEquals(await lee.evaluate(() => document.activeElement?.id), 'saved-heading');
      assertEquals(await b.inputValue(), '## West pier\n\nQuiet water at dusk');
      const final = '## North and west piers\n\nIncoming tide';
      await lee.locator('#title').fill('   ');
      await press(lee, 'Save my version');
      await lee.locator('#title[aria-invalid="true"]').waitFor();
      assertEquals(await lee.evaluate(() => document.activeElement?.id), 'title');
      await lee.locator('#title').fill('Field notes');
      await b.fill(final);
      await press(lee, 'Save my version');
      await saved(lee);
      await text(owner, final);

      // A restored draft can differ from the form defaults without an input event.
      await b.evaluate((el: HTMLTextAreaElement) => {
        el.value = '## Restored draft';
      });
      await a.fill('## Other version');
      await saved(owner);
      await lee.locator('#saved-body').getByText('## Other version').waitFor();
      await press(lee, 'Save my version');
      await saved(lee);
      await text(owner, '## Restored draft');
      await a.fill(final);
      await saved(owner);
      await text(lee, final);

      // The disconnected tab misses a commit. Rejoin with a new Live mount.
      await lee.evaluate(() => globalThis.dispatchEvent(new Event('pagehide')));
      await owner.getByText('Here now · owner', { exact: true }).waitFor();
      await a.fill(final + ' at dawn');
      await saved(owner);
      assertEquals(await b.inputValue(), final);
      await lee.evaluate(() =>
        globalThis.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }))
      );
      await text(lee, final + ' at dawn');
      await lee.locator('.people [data-zev-state="connected"]').waitFor();
      await press(manage, 'Revoke');
      await lee.getByText(/Saving stopped/).waitFor();
      await a.fill('Only the owner sees this');
      await saved(owner);
      assertEquals(await b.inputValue(), final + ' at dawn');
      await owner.goto(edit.slice(0, -5));
      await owner.getByText('Delete…').click();
      await owner.getByRole('button', { name: 'Delete note' }).click();
      await owner.waitForURL(base + '/');
      assertEquals(errors, []);
    } finally {
      await browser.close();
    }
  });
}
