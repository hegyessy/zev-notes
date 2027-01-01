# Folio

A Markdown notebook built one chapter at a time with [Ze’ev](https://github.com/hegyessy/zev). Chapter 5 stores Markdown source in SQLite and formats it for reading. Each save returns to the same address for that note.

Use sample text only. Anyone who can reach this local app can read and change every note. The database holds plain text. Keep it outside the public files and out of version control.

## Write a note

Use Erlang/OTP 28, rebar3, Git, Make, a C compiler and a network connection for the first build. Start in a shell with `ZEV_DATABASE` unset.

```sh
git clone https://github.com/hegyessy/zev-notes.git folio
cd folio
bin/zev build
bin/zev test
bin/zev db setup --offline
bin/zev db status --offline
bin/zev db seed --offline
bin/zev server --port 4000 --no-reload
```

The `--no-reload` flag keeps code edits from interrupting the exercise. Run database commands with the server stopped. Setup applies the schema to `data/folio.sqlite3` when `ZEV_DATABASE` is unset or empty. Skip the optional seed command for an empty notebook. Running it again restores missing samples and keeps any edits to existing ones. Normal startup never seeds the database.

To choose another file, set `ZEV_DATABASE` to the same absolute path for every database command and server launch. Tests create and remove their own databases. Chapter 3's temporary edits must be copied out before stopping that version.

Open [the notebook](http://127.0.0.1:4000/) and choose **New note**. Enter a title and a few lines, then choose **Save note**. Open the saved page in two tabs and choose **Edit** in both. Save in one tab first. The second save leaves the draft visible so you can copy it without overwriting the first edit.

Titles have a 120-character limit. The demo accepts up to 64 KiB of UTF-8 text per note body and rejects encoded requests larger than 1 MiB before rendering. Copy important drafts elsewhere. Type `q().` at the Erlang prompt to stop the server. Restart with the same server command and reopen your bookmark to see the saved version.

The project CLI and libraries come from Ze’ev 0.15.0. Leave `rebar.lock` in place to use the tested versions.

## Preview a draft

Choose **Preview** to read the unsaved Markdown and **Editor** to keep writing. At 1024 CSS pixels or wider, **Split** shows both views and updates as you type. Narrowing the window returns a split view to the editor. Without JavaScript you can still edit, save and read the formatted note.

The browser sends the draft body to this app for preview. Only the save form writes to SQLite. A failed preview shows source text. See [the rendering policy](MARKDOWN.md).

## Work through the chapters

For a particular checkpoint, clone the tag into a new folder. From your projects folder, run

```sh
git clone --branch chapter-01 https://github.com/hegyessy/zev-notes.git folio-01
cd folio-01
git switch -c my-notes
```

Use `chapter-02.1` and `folio-02` for the notebook index, `chapter-03` and `folio-03` for writing, `chapter-04` and `folio-04` for SQLite, or `chapter-05` and `folio-05` for Markdown. The [chapter plan](https://github.com/hegyessy/zev/issues/111) tracks the app and its lessons.

The draft `tutorial` branch carries the Ze’ev documentation site. To preview it alongside the app, run these commands from the app directory in another terminal.

```sh
git worktree add --detach ../folio-guide origin/tutorial
cd ../folio-guide/docs/site
bin/zev server --port 4080
```

Visit [the first chapter](http://127.0.0.1:4080/docs/folio-first). The website uses its own checkout. Your notebook continues to use the published packages.
