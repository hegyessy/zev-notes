Write a packing list, check the formatting and return to the same draft. A saved note and its preview will use one set of rules. Only **Save note** changes the database.

Continue in the [chapter 4 project](/docs/folio-storage) with the server stopped. Keep the database and sample notes. Compare your work with [chapter 5](https://github.com/hegyessy/zev-notes/tree/chapter-05).

## Choose what to render {#policy}

A writer could paste HTML or a link that runs a script. The [Ze’ev Markdown renderer](/docs/markdown) is for files you control. For the notebook, use its underlying parser, Mörk, and decide which parts of a document can become HTML.

Insert this entry inside the `deps` list in `rebar.config`, immediately before the first dependency. Keep the comma and the remaining dependencies.

@snippet folio_dependency "rebar.config · inside deps"

Replace the application description so Erlang starts the parser’s dependencies.

@snippet folio_preview_apps "src/folio.app.src"

Create this module. The parser turns the document into a tree. For example, a paragraph can contain text and a list of words in bold. Each clause of `element_html/2` handles one shape of the tree.

@snippet folio_format "src/folio_markdown.erl"

Try tracing `**film**`. The strong clause adds a fixed pair of tags. The text clause escapes the word between them. The same escaping makes a pasted HTML tag visible as text. Images keep their descriptions without contacting another server. Only direct lowercase HTTPS addresses with a host, no user information and at most 2048 bytes can open as links. Reference links keep their labels.

<details class="explainer"><summary>What stops a long preview?</summary><p>A monitor tells the caller when another Erlang process stops. The worker sends its result in the exit reason. A 300 millisecond deadline and a heap limit constrain each attempt. We also bound the input, nesting and output. If the worker fails or meets an unfamiliar node, the reader sees the source. These limits apply to individual previews. Keep this demo local.</p></details>

## Share the formatter {#server}

Replace the route module. The saved page marks the formatter’s output as rendered HTML with the <code>{zev_html, Html}</code> tag. The tag tells Mustache to insert that content directly. It cannot make arbitrary text safe. Leave the original body as ordinary escaped data.

@snippet folio_preview_app "src/folio.erl"

The preview uses a POST so the draft stays out of the URL. The browser sends the body and its form token. After checking the request, the handler returns JSON, a small message the script can read. It never calls the notebook’s save functions.

Replace the reading template. If formatting fails, the original text goes into a preformatted block.

@snippet folio_formatted "priv/views/note.mustache"

## Put two views beside each other {#views}

Replace the editor. There is still one text area. The view buttons use `type="button"` so switching views cannot submit the form.

@snippet folio_preview_editor "priv/views/editor.mustache"

Create the script below. It leaves the source control in place and updates the preview after a pause in typing. When another edit arrives, cancel the old request and check which response belongs to the current draft. Only the formatter’s output goes into `innerHTML`. If a request fails, `textContent` displays the draft literally.

@snippet folio_preview "priv/static/preview.js"

Replace the stylesheet. The script and the media query agree on the same boundary. At 1024 CSS pixels both columns fit. Below that width the split option disappears and an active split returns to the editor.

@snippet folio_preview_css "priv/static/site.css"

## Check a packing list {#check}

Replace the tests. Look for checks on Unicode, task lists, code, raw HTML and blocked links.

@snippet folio_preview_tests "test/folio_tests.erl"

Run `bin/zev build` and `bin/zev test`. Keep the updated `rebar.lock`. Expect three tests to pass. Start the app with `bin/zev server --port 4000 --no-reload`.

1. Open [New note](http://127.0.0.1:4000/new). Title it “Crossing”. Enter `## Packing list`, a blank line and `- [x] **Film**`.
2. From the note text, press Shift+Tab until **Preview** has focus, then press Enter. On a Mac with Safari, you may need Option+Shift+Tab. Look for a heading, a checked box and a bold word. Select **Editor**. The original punctuation should still be there.
3. Widen the window to at least 1024 pixels. Choose **Split** and add `- [ ] Camera` on a new line. Watch the preview change. Narrow the window and check that the text remains editable.
4. Save, then choose **Edit**. Change the text, preview it and return to the notebook without saving. Reopen the note. The list you saved should still be there.

Without JavaScript the form still saves and the reading page still formats Markdown. Stop the server with `q().`.

Continue with [Find notes by text and tag](/docs/folio-search) to bookmark a search.
