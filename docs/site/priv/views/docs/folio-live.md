Select a word in the editor while a preview is on its way. The formatted heading should appear beside you and the selection should stay exactly where you left it.

Start from [Make notebooks private](/docs/folio-private). Stop the server, stay in `folio/` and keep the same database and writers. Compare your files with [chapter 8](https://github.com/hegyessy/zev-notes/tree/chapter-08).

## Add Live {#setup}

A **Live component** is a small part of a page that an Erlang process can update while the page stays open. Add this line immediately after `{deps, [` in `rebar.config`. Keep the comma and the existing dependencies.

@snippet folio_live_dependency "rebar.config · first dependency"

Replace the application description so Erlang starts Live with Folio.

@snippet folio_live_apps "src/folio.app.src"

## Format a numbered copy {#component}

Create the preview module. Ze’ev calls `mount/1` to draw the initial page and again to start a connected component. Both start empty. The component only sees a copy of the draft when the writer requests a preview.

@snippet folio_live_preview "src/folio_preview.erl"

Follow a change through `handle_event/3`. Its three arguments are the event name, a map of fields and the previous state. The pair `{N, Result}` keeps a request number with its formatted result. The number goes through `binary_to_integer` before it can appear in HTML. The only markup we accept for the note comes from the restricted formatter in [chapter 5](/docs/folio-markdown).

The input limit is still 64 KiB. The component allows 240 KiB of formatted text, leaving space for the form in Live’s default 256 KiB render budget. With no usable result, the browser can still try the original preview route. The component has no database calls.

## Keep the editor independent {#editor}

Replace the route module. Only the two editor addresses need the Live middleware. Keep the browser and writer checks in front of it on both GET and POST. Live handles its own messages. The ordinary form still reaches `save/1`.

@snippet folio_live_app "src/folio.erl"

Replace the editor template. Find `{{{live}}}` after the closing form tag. The hidden component has a form of its own, so the browser never has to nest one form inside another. The visible textarea, revision and save button all stay in the original form.

@snippet folio_live_editor "priv/views/editor.mustache"

Replace the preview script. Split view waits for a short pause and skips unfinished characters while an input method is composing them. The script copies the text and ticket into the Live form and sends an input event. On a matching response it copies the formatted nodes into the reading pane. The textarea stays in place.

@snippet folio_live_script "priv/static/preview.js"

<details class="explainer"><summary>What happens when the connection drops?</summary><p>The editor uses the read-only preview route while Live reconnects. It also tries that route if the current ticket has no result after 1.5 seconds. If that fails too, it shows the Markdown as plain text. The editor ignores late replies for older tickets. Saving still uses the separate form and its own timer.</p></details>

## Try a delayed preview {#check}

Replace the tests. The new test sends a numbered draft, checks that HTML in the source stays escaped and verifies that malformed input leaves the last result alone.

@snippet folio_live_tests "test/folio_tests.erl"

Run `bin/zev build`, then `bin/zev test`. Expect ten tests to pass. Start `bin/zev server --port 4000 --no-reload` and sign in at [Folio](http://127.0.0.1:4000/).

1. Choose **New note**. Leave the title blank so the autosave timer waits. At 1024 pixels or wider choose **Split**. On a phone use **Editor** and **Preview** in turn.
2. Type `## First boat`, change “First” to “Last” and select “boat”. Check the heading and the selection. Try an accented character or a character entered in several keystrokes.
3. In your browser’s developer tools, take the network offline, edit the text and wait. The draft should remain in the editor. Go online again and type another line. The formatted preview should return.
4. Check the notebook in another tab. There should be no new note. Now give the draft a title, wait for **Saved** and refresh the other tab. One new note should appear.

Without JavaScript, **Save note** still opens the formatted page. Stop the server with `q().` when finished.

Next, [share a notebook](/docs/folio-sharing) with another writer.
