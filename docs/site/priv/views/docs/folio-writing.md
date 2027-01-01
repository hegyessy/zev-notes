Write a note, correct a mistake and decide whether to delete it. Then try saving two edits to the same note. You’ll see how to keep the second draft without overwriting the first save.

Continue in the [chapter 2 notebook](/docs/folio-notebook) with the server stopped. You can compare your work with [chapter 3](https://github.com/hegyessy/zev-notes/tree/chapter-03).

## Add browser sessions {#sessions}

Use sample text. Everyone who can reach this local server can read and edit the same notebook. Restarting the app restores the three original notes. Copy anything you want to keep before stopping.

Run this command from `folio/`.

@snippet folio_sessions "Terminal · folio/" terminal

Keep the dependency changes to `rebar.config` and `src/folio.app.src`. The command also adds session settings to the app module. You’ll replace that module below.

A [session](/docs/sessions) lets the app recognize a returning browser. Ze’ev puts a token into the page so the browser can send it back with a form. The server checks the token and request origin before changing a note. This guards against cross-site request forgery (CSRF). It doesn’t establish who the writer is.

## Keep the notebook in memory {#memory}

Move the sample notes out of the route module. Create these two files.

@snippet folio_samples "src/folio_samples.erl"

@snippet folio_memory "src/folio_notes.erl"

The notebook lives in an Erlang process. Each call runs to completion before the next one begins. A **revision** is a value that changes with each save. The slug stays the same so bookmarks keep working.

Imagine both tabs opened revision A. The first edit checks A and saves revision B in the same call. The next edit still presents A, so the process returns `conflict`. Deletion uses the same check.

<details class="explainer"><summary>Read the Erlang process</summary><p><code>gen_server</code> is an OTP behaviour for a process that handles requests. <code>init/1</code> supplies its initial list. Each <code>handle_call/3</code> clause returns a reply and the state for the next call. In the pattern <code>#{revision := Revision}</code>, the variable already has a value from the request. Erlang accepts the pattern only if that value matches the stored revision.</p></details>

## Handle a save {#save}

Replace the app module. Start with the routes at the top. Each form has a GET to show it and a POST to submit it. Both pass through `zev:browser()`. The app supervisor starts the notebook through `children/0`. If that process restarts, its changes are lost.

@snippet folio_writing "src/folio.erl"

Follow the results of `save/1`.

- **303** sends the browser to the saved note. Reloading that page repeats the read.
- **422** returns the submitted values with a message about the title or body. This example allows a title of up to 120 characters and 64 KiB of UTF-8 body text. The encoded request has a separate 1 MiB limit. Larger requests can be rejected before the editor runs.
- **409** keeps the draft for copying and removes the save button. Reopen the latest note before combining edits.
- **503** means the notebook could not confirm a result. Check the notebook before trying again. A second create could otherwise add a duplicate.

## Build the editor {#editor}

Replace the home and note templates. The index links to a blank editor. A saved note links to its own edit and delete pages.

@snippet folio_writing_index "priv/views/home.mustache"

@snippet folio_read "priv/views/note.mustache"

Create the editor. Its two hidden inputs answer different questions. Did this [form](/docs/forms) come from the browser session? Is the writer editing the current version? Keep the line break just after the opening textarea tag. Browsers drop that first newline, leaving any blank line the writer entered intact.

@snippet folio_editor "priv/views/editor.mustache"

Create the confirmation page. Opening the link leaves the note alone. Only the button submits a deletion.

@snippet folio_delete "priv/views/delete.mustache"

Replace the stylesheet. Light and dark themes use neutral shades. Underlines and outlines make links and keyboard focus visible.

@snippet folio_writing_css "priv/static/site.css"

## Try two tabs {#check}

Replace the test. It starts its own notebook process because the test client supplies a session without starting the app’s children.

@snippet folio_writing_tests "test/folio_tests.erl"

Run `bin/zev build`, then `bin/zev test`. Expect the notebook test to pass. Run `bin/zev server --port 4000 --no-reload`. Turning off reload keeps source edits from restarting this temporary notebook.

1. Open [Folio](http://127.0.0.1:4000/) and choose **New note**. Enter spaces for the title, write two lines and save. Expect a title message and both lines of text.
2. Give the note a title and save again. Open its address in a second tab. Choose **Edit** in both tabs.
3. Save a change in the first tab. Write something different and save in the second. Your second draft should remain visible. Copy it before leaving the page.
4. Open the note from the notebook. The first change should still be there. Choose **Delete…**, then **Cancel**. Repeat and confirm deletion. The bookmark should now show the missing page.

Stop with `q().` at the Erlang prompt. Start the app again and check that only the three sample notes remain.

Continue with [Keep notes across restarts](/docs/folio-storage) to save the next note in SQLite.
