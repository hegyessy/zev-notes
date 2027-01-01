# Folio

A Markdown notebook built one chapter at a time with [Ze’ev](https://github.com/hegyessy/zev). Chapter 3 adds writing, editing and confirmed deletion. Notes are plain text. Each save returns to the same address for that note.

Use sample text only. Anyone who can reach this local app can read and change every note. Restarting the server or its notebook process restores the three examples and discards changes.

## Write a note

Use Erlang/OTP 28, rebar3, Git and a network connection for the first build.

```sh
git clone https://github.com/hegyessy/zev-notes.git folio
cd folio
bin/zev build
bin/zev test
bin/zev server --port 4000 --no-reload
```

The `--no-reload` flag prevents a source change from restarting the in-memory notebook while you write.

Open [the notebook](http://127.0.0.1:4000/) and choose **New note**. Enter a title and a few lines, then choose **Save note**. Open the saved page in two tabs and choose **Edit** in both. Save in one tab first. The second save leaves the draft visible so you can copy it without overwriting the first edit.

Titles have a 120-character limit. The demo accepts up to 64 KiB of UTF-8 text per note body and rejects encoded requests larger than 1 MiB before rendering. Copy important drafts elsewhere. Type `q().` at the Erlang prompt to stop the server.

The project CLI and libraries come from Ze’ev 0.15.0. Leave `rebar.lock` in place to use the tested versions.

## Work through the chapters

For a particular checkpoint, clone the tag into a new folder. From your projects folder, run

```sh
git clone --branch chapter-01 https://github.com/hegyessy/zev-notes.git folio-01
cd folio-01
git switch -c my-notes
```

Use `chapter-02` and `folio-02` for the notebook index, or `chapter-03` and `folio-03` for writing. The [chapter plan](https://github.com/hegyessy/zev/issues/111) tracks the app and its lessons.

The draft `tutorial` branch carries the Ze’ev documentation site. To preview it alongside the app, run these commands from the app directory in another terminal.

```sh
git worktree add --detach ../folio-guide origin/tutorial
cd ../folio-guide/docs/site
bin/zev server --port 4080
```

Visit [the first chapter](http://127.0.0.1:4080/docs/folio-first). The website uses its own checkout. Your notebook continues to use the published packages.
