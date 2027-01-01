Turn the [first note](/docs/folio-first) into a notebook with three entries. You’ll be able to bookmark a note, reload it and return to the list, even with JavaScript disabled.

Continue in `folio/` with the server stopped. The [chapter 2 checkpoint](https://github.com/hegyessy/zev-notes/tree/chapter-02.1) contains the finished files.

## Give each note an address {#routes}

Replace the application module. The home page now lists all three notes. The original packing reminder moves to `/notes/ferry`.

@snippet folio_notebook "src/folio.erl"

A **slug** is a short name for an item in a URL. Each of these three fixed slugs uses only lowercase letters. A title can change without breaking a bookmark. Keep slugs unique and independent of titles.

The [route](/docs/routing) `/notes/:slug` captures one part of the path. For `/notes/blue`, `zev_http:param` returns the text `blue`. The function looks up that name in the list. An unknown name gets the same 404 page as a missing route.

<details class="explainer"><summary>Read the lookup</summary><p><code>fun(Note) -&gt; … end</code> defines a function on the spot. It compares each note’s slug with the requested one using <code>=:=</code>, which tests exact equality. <code>lists:search/2</code> stops at the first match. The two branches of <code>case</code> handle a match and the result <code>false</code> when there is none.</p></details>

## Share a layout {#pages}

Replace the [layout](/docs/layouts). It gives every page a link home, a browser tab title and the same stylesheet. The fallback title applies when a route is missing.

@snippet folio_layout "priv/views/layouts/site.mustache"

Replace the home template. Inside the `data.notes` section, Mustache repeats a list item for each note. The names `slug`, `title` and `date` refer to that item.

@snippet folio_index "priv/views/home.mustache"

Create the template for one note. Double braces escape the text. Save triple braces for the layout’s trusted HTML slots. You can learn more about [how templates find values](/docs/templates).

@snippet folio_note "priv/views/note.mustache"

Replace the stylesheet. The notebook uses one column and a monochrome palette. The title has room to wrap, while the date keeps its width. Preserving line breaks lets you read the two parts of the blue paint note as you wrote them.

@snippet folio_css "priv/static/site.css"

## Follow a bookmark {#check}

Replace the first test. It checks that each path in the index opens the right note and that both a missing note and a missing route return 404.

@snippet folio_notebook_tests "test/folio_tests.erl"

Run `bin/zev test` from `folio/`. Expect the notebook test to pass. Run `bin/zev server --port 4000` and open [the notebook](http://127.0.0.1:4000/).

1. Open **A study in blue**. Copy the address to a new tab. You should see the same text with a break before the mixing instructions.
2. Follow **← Notebook**. Move to **Lemons & jasmine** with the keyboard and press Enter. In Safari on a Mac, use Option-Tab to move between links. Check that the browser tab shows the title with one ampersand.
3. Visit [a missing note](http://127.0.0.1:4000/notes/missing). Follow **Go back home** to return to the index.

Type `q().` at the Erlang prompt to stop. For practice, change a title in `notes/0` and update the matching test. Restart the server. Your old bookmark should still work because you kept the slug.

Continue with [Write and edit notes](/docs/folio-writing) to change the notebook from your browser.
