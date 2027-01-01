# Folio

A Markdown notebook built one chapter at a time with [Ze’ev](https://github.com/hegyessy/zev). Chapter 9 lets you invite another local writer and see who has the notebook open.

Use sample text on a trusted computer. SQLite stores notes in plain text and browser history can include titles, URLs and searches. Anyone with access to the files or the operator terminal can read the database. This is a loopback tutorial with in-memory sessions and no sign-in throttling or password recovery. Keep it off public networks.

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
sh bin/writer owner
sh bin/writer lee
bin/zev server --port 4000 --no-reload
```

Enter a different throwaway password twice for each writer when prompted. Use at least 15 characters and at most 1024 UTF-8 bytes. The writer command needs a POSIX shell and runs with the server stopped. Names start with a lowercase English letter and allow lowercase English letters, digits and underscores up to 24 characters. Names are permanent. The command refuses duplicates.

The `--no-reload` flag keeps code edits from interrupting the exercise. Run database commands with the server stopped. Setup applies the schema to `data/folio.sqlite3` when `ZEV_DATABASE` is unset or empty. Skip the optional seed command for an empty notebook. Running it again restores missing samples and keeps any edits to existing ones. Normal startup never seeds the database.

To choose another file, set `ZEV_DATABASE` to the same absolute path for every database command and server launch. Tests create and remove their own databases. Chapter 3's temporary edits must be copied out before stopping that version.

**Upgrading an existing notebook** — Stop the server and back up your database first. Use the same path, run build, test, setup and status above, then create only missing writers and start the server. Skip the seed step. Upgrading from chapter 8 adds a memberships table. Notes from before chapter 7, including samples, belong to `owner`. Only the local operator can create that writer. Creating another writer first gives that person an empty notebook. Keep the backup for use with older code.

Open [the notebook](http://127.0.0.1:4000/), sign in as `owner` and choose **New note**. Enter a title and a few lines, then choose **Save note**. Open the saved page in two tabs and choose **Edit** in both. Save in one tab first. The second save leaves the draft visible so you can copy it without overwriting the first edit.

Open a separate browser profile and sign in as `lee`. Paste the saved address from `owner`. Expect “Page not found”. Try the same title in search. Only your own notes appear. Use **Sign out** to end this session. Sessions expire after 30 minutes of inactivity or eight hours total, and restarting the app ends all sessions. Close open tabs on a shared device. Signing out cannot erase text already displayed or cancel a request already running.

Titles have a 120-character limit. The demo accepts up to 64 KiB of UTF-8 text per note body and rejects encoded requests larger than 1 MiB before rendering. Copy important drafts elsewhere. Type `q().` at the Erlang prompt to stop the server. Restart with the same server command and reopen your bookmark to see the saved version.

The project CLI and libraries come from Ze’ev 0.15.0. Leave `rebar.lock` in place to use the tested versions.

## Share a notebook

As `owner`, open **Sharing** in another tab. Invite `lee` as a reader. In a separate browser profile, sign in as `lee`, open **Sharing**, accept and follow **owner’s notebook**. The invitation expires after 24 hours. After acceptance, access lasts until the writer leaves or the owner revokes it. Sharing covers the whole notebook, including future notes.

Readers can browse and search. Editors can also create and update notes. Only the owner can delete notes or manage access. Change roles under **Sharing**. Copy any draft before reloading an open editor when access changes. A role change cannot erase content already displayed.

**Here now** counts each name once across connected notebook, note and editor tabs on this server. It needs JavaScript. Closing the last tab removes the name when the server detects the disconnect. People see who else is present, while drafts stay in their own editors.

## Save after a pause

With JavaScript on, changes to the title, tags or body save after two seconds of inactivity. Supply a title first. When using an input method, the timer starts after you finish composing the character. The first save changes the address to the note’s edit page. **Saved** means the server acknowledged your changes. **Save note** sends the same request immediately when idle and opens the reading page unless you keep typing. The ordinary form works without scripts.

Edits made during a save wait for its revision. If another writer saved first or a request has an uncertain outcome, automatic writes stop. Copy the draft and check the notebook in another tab before combining changes. A draft lives in this tab until saved. Closing it early can lose work. This is optimistic concurrency, with no automatic merging of simultaneous edits.

## Preview a draft

Choose **Preview** to read the current Markdown and **Editor** to keep writing. At 1024 CSS pixels or wider, **Split** shows both views and updates as you type. Narrowing the window returns a split view to the editor. Without JavaScript you can still edit, save and read the formatted note.

The browser sends a numbered copy of the draft body to a Ze’ev Live component. The visible textarea stays in the save form. If Live is unavailable or takes over 1.5 seconds, the editor uses the read-only HTTP preview. An explicit end to the Live session clears the preview. Copy any unsaved text before signing in again. The preview itself never writes. The independent autosave timer still runs while previewing edits. A failed preview shows source text. See [the rendering policy](MARKDOWN.md).

## Find a note

Add up to eight comma-separated tags when saving. Each tag can have up to 32 characters. Spaces inside a tag are fine. Folio trims and folds case, so `Film, film` gives one tag. Click a tag to filter, or combine a tag with a literal, case-sensitive search in titles and Markdown source.

The newest ten notes by creation ID come first. **Older** and **Newer** keep the filters in the URL. Copy the URL to return to that view of the current notebook. Search terms and tags can appear in browser history and logs. On localhost a shared address only works against the same local notebook.

## Work through the chapters

For a particular checkpoint, clone the tag into a new folder. From your projects folder, run

```sh
git clone --branch chapter-01 https://github.com/hegyessy/zev-notes.git folio-01
cd folio-01
git switch -c my-notes
```

Use `chapter-02.1` and `folio-02` for the notebook index, `chapter-03` and `folio-03` for writing, `chapter-04` and `folio-04` for SQLite, `chapter-05` and `folio-05` for Markdown, `chapter-06` and `folio-06` for search, `chapter-06.1` and `folio-idle` for autosave, `chapter-07` and `folio-private` for private notebooks, `chapter-08` and `folio-live` for Live preview, or `chapter-09` and `folio-sharing` for shared notebooks. The [chapter plan](https://github.com/hegyessy/zev/issues/111) tracks the app and its lessons.

The draft `tutorial` branch carries the Ze’ev documentation site. To preview it alongside the app, run these commands from the app directory in another terminal.

```sh
git worktree add --detach ../folio-guide origin/tutorial
cd ../folio-guide/docs/site
bin/zev server --port 4080
```

Visit [the first chapter](http://127.0.0.1:4080/docs/folio-first). The website uses its own checkout. Your notebook continues to use the published packages.
