Type a few lines in the editor, pause and watch “Unsaved changes” become “Saved”. Keep typing while a save is in progress. The editor will use the new revision for the next save without replacing your text or moving the caret.

This follow-up starts from [Find notes by text and tag](/docs/folio-search). Stop the server with `q().` and work in `folio/`. Keep the same database. Compare your files with the [autosave checkpoint](https://github.com/hegyessy/zev-notes/tree/chapter-06.1).

## Acknowledge a save {#receipt}

Without scripts the ordinary save form redirects to the reading page. The editor needs a different response when it saves in the background. It needs the note’s slug to find that note again and its latest revision to protect the next edit.

Replace the route module. A request with `autosave=yes` uses the same origin, form token, validation and revision checks as the save button. Only the response changes. The browser gets a small JSON message and stays on the page.

@snippet folio_idle_app "src/folio.erl"

If the server replies with 422, the writer can correct the input. A 409 means the draft’s revision no longer matches. An interrupted connection leaves the result uncertain. The server may have saved the note even though its reply never reached the browser.

## Wait for a pause {#timer}

Replace the editor template and its stylesheet. The form asks the browser to turn off automatic field restoration. Restoring old text alongside a fresh revision could let a stale draft overwrite a newer save. Keep `priv/static/preview.js` from chapter 5. The status line belongs to the editor, so it stays visible when you switch between writing and previewing.

@snippet folio_idle_editor "priv/views/editor.mustache"

@snippet folio_idle_css "priv/static/site.css"

Create the second browser module below. Each edit resets a two-second timer. This is called **debouncing**. A sequence of keystrokes can become one save. Wait for a title before creating a note. Pause the timer while an input method is composing a character.

@snippet folio_idle_script "priv/static/autosave.js"

Follow the first save from `/new`. The script captures the fields, then waits for the server. While waiting, it keeps the editor usable and prevents a second submission. After success it changes the form’s destination and the browser address to the new edit page. The next save updates that note.

<details class="explainer"><summary>What if I type during a save?</summary><p>Imagine the first request carries “boat”. You type “boat trip” while the server is working. The response acknowledges only “boat”. The script keeps “boat trip” in the textarea, updates the hidden revision and schedules the remaining edit. If you have already paused for two seconds, that edit can go straight away.</p></details>

The **Save note** button uses the same function immediately and opens the reading page if no newer input is waiting. The preview request still only formats text. Your edits can now save while you are looking at Preview or Split. Without JavaScript, use **Save note** as before.

## Try two writers {#check}

Replace the test module. The autosave test checks a rejected form token, invalid titles, bodies and tags, a successful create, an update and a stale save. The last test leaves the database pool stopped and checks that an unconfirmed create cannot be submitted again from the returned page.

@snippet folio_idle_tests "test/folio_tests.erl"

Run `bin/zev build`, then `bin/zev test`. Expect six tests to pass. Run `bin/zev server --port 4000 --no-reload`.

1. Open [New note](http://127.0.0.1:4000/new). Give it a title, type a paragraph, then pause for two seconds. Wait for **Saved**. The address should end in `/edit`.
2. Open that address in a second tab. In the first tab, add a line and wait for **Saved** again.
3. In the second tab, write something different and pause. Expect a message that the note changed elsewhere. Your draft should still be visible, and saving should be paused.
4. Copy that draft, then open the note from the notebook in a fresh tab. The first tab’s change should be there. Combine the two edits yourself and wait for **Saved**.

If a save is unconfirmed, copy the draft and check the notebook in a separate tab. Automatically resending a create could make a duplicate. Unsaved changes live in the current tab. Closing it early can lose them. Stop the server with `q().` after checking the saved note.

Next, [give each writer a private notebook](/docs/folio-private).
