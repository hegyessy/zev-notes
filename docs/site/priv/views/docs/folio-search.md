Find a note by a word in its title or Markdown source. Then narrow the results to one tag, turn the page and bookmark that view. The search and page links work with JavaScript off.

Continue from [Read and preview Markdown](/docs/folio-markdown). Stop the app with `q().` and make a [backup](/docs/database-operations) before changing the database. Use the same file as before. You can compare your work with [chapter 6](https://github.com/hegyessy/zev-notes/tree/chapter-06).

## Give a note several tags {#tags}

A note about the ferry might belong under both “travel” and “film”. Give each tag its own row with a reference to the note. The reference is the note’s numeric ID. Two notes can use the same tag.

Create the tag module. The first function describes the new table. The indexes help SQLite look up the tags for a note and find notes with a given tag.

@snippet folio_tag "src/folio_tag.erl"

The editor accepts up to eight comma-separated names. Case folding lets “Film” and “film” match. Normalizing Unicode brings equivalent spellings of accented characters into the same form. The sorted list keeps only one copy of each name. The form accepts a maximum of 2048 bytes for the tag field and each normalized name can have up to 32 characters and 128 bytes.

Replace the note model. The new relationship lets the store fetch the tag rows for each note. Existing notes can have an empty list.

@snippet folio_search_note "src/folio_note.erl"

## Make a page you can bookmark {#page}

Create the search module. In `/?q=Film&tag=travel`, the two values after the question mark are **query parameters**. The browser sends them with a GET request. The server reads them using `zev_http:query/1` and checks the values before asking the store for records.

@snippet folio_search "src/folio_search.erl"

The text search uses literal, case-sensitive matching. A percent sign means a percent sign. With a tag selected, the `any` condition also requires a matching tag row. Including the tags loads all the labels for each matching note.

The original notebook put recent edits first. The sample notes may change order after upgrading because they keep their original IDs. This chapter uses creation order so editing a note leaves its position alone. Suppose the ten newest matching notes have IDs 25 through 16. **Older** adds `older=16` and asks for IDs below 16. Two identical titles cannot confuse that boundary.

<details class="explainer"><summary>Why reverse the newer page?</summary><p>Suppose you are below ID 16. To move back one page, ask for the nearest larger IDs first. Ascending order gives you those ten. Reversing that short list puts the newest note at the top again. The two small queries in <code>more/6</code> check whether a link in either direction has somewhere to go.</p></details>

## Save the note and tags together {#store}

Replace the notebook functions. A transaction keeps the note and its tags together. If inserting a replacement tag fails after removing the old ones, SQLite restores both the old tags and the old note. The revision check still comes before changing either.

@snippet folio_tagged_store "src/folio_notes.erl"

A **snapshot** lets the list, its tags and the page links see the same database state during one request. Reopening a bookmark later runs the search again against the current notebook.

## Add the search form {#forms}

Replace the app module. A failed save sends the writer’s tag text back to the editor. A search with an invalid page boundary returns an error and a way to clear the filters.

@snippet folio_search_app "src/folio.erl"

Replace these three templates. The search form sends only the text and the tag. Starting a different search therefore drops the old page boundary. The save form still uses POST and a browser token.

@snippet folio_filters "priv/views/home.mustache"

@snippet folio_tagged_editor "priv/views/editor.mustache"

@snippet folio_tagged_read "priv/views/note.mustache"

Replace the stylesheet. A narrow screen gives the search field its own line. A wide split editor puts the title and tags alongside each other.

@snippet folio_search_css "priv/static/site.css"

## Try a saved search {#check}

Replace the tests. The search test creates eleven notes with the same title in its own database. Look for ten results on the first page, one on the second and the same first ten after going back.

@snippet folio_search_tests "test/folio_tests.erl"

Run `bin/zev build` and then `bin/zev test`. Expect four tests to pass. With the server still stopped, apply the migration from `folio/`.

@snippet folio_migrate "Terminal · folio/" terminal

Expect the status command to report “Schema is up to date.” Start with `bin/zev server --port 4000 --no-reload`. Your [notebook](http://127.0.0.1:4000/) should still contain the earlier notes. There is no need to run the seed command.

1. Create “Crossing” with tags `Ferry, Film & paper, ferry` and body `Tea & 50% + 雪`. Save. You should see two tag links.
2. Choose **#film & paper**. Enter `50% + 雪` in Search and press Enter. Bookmark the address. Try `coffee` instead. Expect no matches in this example.
3. Use Back and Forward. Open your bookmark again. Check the text, tag and results. With more than ten matches, try **Older** and **Newer** as well.
4. Select **Clear filters** to see the notebook again. Stop the app with `q().`.

Search terms and tags appear in URLs and can turn up in history or logs. Use sample data. A localhost bookmark only reaches the same notebook on a machine running it.

Continue with [Save after a pause](/docs/folio-autosave) to save drafts while the editor stays open.
