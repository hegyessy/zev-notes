# Folio

A Markdown notebook built one chapter at a time with [Ze’ev](https://github.com/hegyessy/zev). Chapter 14 [deploys an OTP release on Render](RENDER.md) using a fresh, disposable notebook. The original local SQLite workflow remains the default.

Use sample text on a trusted computer. SQLite stores notes in plain text and browser history can include titles, URLs and searches. Anyone with access to the files or the operator terminal can read the database. Keep the local server on loopback. The deployment exercise uses HTTPS, in-memory sessions and a single concurrent sign-in check. It has no password recovery or per-client rate limits.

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

**Upgrading an existing notebook** — Stop the server and back up your database first. Use the same path, run build, test, setup and status above, then create only missing writers and start the server. Skip the seed step. Chapter 9 adds memberships and chapter 11 adds attachments and file parts. Chapter 12 adds note history. Notes from before chapter 7, including samples, belong to `owner`. Only the local operator can create that writer. Creating another writer first gives that person an empty notebook. Keep the backup for use with older code.

Open [the notebook](http://127.0.0.1:4000/), sign in as `owner` and choose **New note**. Enter a title and a few lines, then choose **Save note**. Open the saved page in two tabs and choose **Edit** in both. Edit a different line in each tab. Wait for both edits to appear in both tabs.

Open a separate browser profile and sign in as `lee`. Paste the saved address from `owner`. Expect “Page not found”. Try the same title in search. Only your own notes appear. Use **Sign out** to end this session. Sessions expire after 30 minutes of inactivity or eight hours total, and restarting the app ends all sessions. Close open tabs on a shared device. Signing out cannot erase text already displayed or cancel a request already running.

Titles have a 120-character limit. The demo accepts up to 64 KiB of UTF-8 text per note body and rejects encoded requests larger than 1 MiB before rendering. Copy important drafts elsewhere. Type `q().` at the Erlang prompt to stop the server. Restart with the same server command and reopen your bookmark to see the saved version.

The project CLI and libraries come from Ze’ev 0.15.0. Leave `rebar.lock` in place to use the tested versions.

## Operate a PostgreSQL notebook

Follow the [migration and recovery exercise](OPERATIONS.md) with a disposable copy. The application, offline commands and writer tool use the same explicit database selection. Use only one application instance. A PostgreSQL outage returns an error and never redirects writes to SQLite.

## Share a notebook

As `owner`, open **Sharing** in another tab. Invite `lee` as a reader. In a separate browser profile, sign in as `lee`, open **Sharing**, accept and follow **owner’s notebook**. The invitation expires after 24 hours. After acceptance, access lasts until the writer leaves or the owner revokes it. Sharing covers the whole notebook, including future notes.

Readers can browse and search. Editors can also create and update notes. Only the owner can delete notes or manage access. Change roles under **Sharing**. Copy any draft before reloading an open editor when access changes. A role change cannot erase content already displayed.

**Here now** counts each name once across connected notebook, note and editor tabs on this server. It needs JavaScript. Closing the last tab removes the name when the server detects the disconnect. Only committed versions are shared with other writers.

## Save after a pause

With JavaScript on, changes to the title, tags or body save after two seconds of inactivity. Supply a title first. When using an input method, the timer starts after you finish composing the character. The first save changes the address to the note’s edit page. **Saved** means the server acknowledged your changes. **Save note** sends the same request immediately when idle and opens the reading page unless you keep typing. The ordinary form works without scripts.

Edits made during a save wait for its revision. If the outcome is uncertain, automatic writes stop. Copy your draft and check the notebook in another tab. By default, an unsaved draft lives only in this tab. Closing it early can lose work.

## Recover a draft or restore a version

On a trusted device, check **Keep a recovery copy on this device** in the editor. Look for **Local copy kept** before leaving. After an interruption, sign in as the same writer in the same browser profile and reopen the same editor, or **New note** for an unconfirmed first save. Expand the local copy and choose **Review draft** before typing. Compare, combine and explicitly save. Choose **Discard copy** to forget a draft instead.

Each editing page keeps its own plain-text copy in local storage, scoped by writer, notebook and note. A successful save clears that copy once there are no newer edits. Copies expire after 24 hours from the last write and are pruned on the next signed-in page load. Signing out with JavaScript clears all Folio copies at this origin, including other tabs. Closing a tab, losing access or restarting the server does not clear them. Browser storage can fail or be cleared early. Other users of the device and scripts at this origin can read it. Clear site data if cleanup fails.

A timeout never triggers a blind replay. New notes use a random attempt ID scoped to writer and notebook. Retrying a recovered first save finds the existing note instead of duplicating it, even if the draft has changed. Copy additional edits across manually. Deleting a note frees that identity. Later saves check the reviewed revision.

On the reading page, the owner can open **Version history**, compare earlier text and select **Restore this version**. Each edit or restoration that changes content saves the previous title, tags and Markdown in the same transaction. Folio keeps ten earlier versions. Autosaves count, so these may cover only a few minutes. Restoring preserves attachments and fails if the current revision changed. Deleting the note removes its history.

## Edit together

Give `lee` editor access, open the same note in both profiles and edit different lines before the next autosave. Both editors should end up with both changes. Now change the same line differently in both profiles. One save wins. The other editor keeps the local text and shows the **Saved version** above it. Combine the changes in the editable fields. **Save my version** replaces all three saved fields with your draft only if the displayed revision is still current. If someone saved again, review the new comparison. To abandon your draft instead, reload and confirm.

### How updates work

- Every write to an existing note carries an opaque revision. The server checks it inside the authorized write transaction. A stale write returns HTTP 409 and changes nothing. Ordinary forms without JavaScript retain the manual copy and reopen workflow.
- After a commit the server groups changes into at most one Live hint per notebook every 500 ms. A hint carries no note text. Each open editor compares its own revision through a session and CSRF protected POST to the note’s `/current` endpoint. An unchanged note returns only the revision. There is one read in flight per tab and at least 750 ms between starts. A new connection checks again. A failed read offers **Check for changes**. Successful reads can extend the session’s idle timeout.
- A save invalidates older reads. A repeated revision is harmless. Three-way comparison uses the last acknowledged version, this draft and the latest saved snapshot. Equal values and one-sided changes combine. Title and tags each count as one field. If both bodies changed and all line counts match, compare each line by position. Different edits to the same line or a change in line count on concurrent body edits require review. There is no move detection. Saved updates refresh the preview and map the selection around changed text. Composition defers updates.
- Live runs on one server. A missed notification can delay an update until reconnect or the next check. Revision checks still protect writes. Losing access stops saving and leaves the local draft available to copy.

## Attach a file

After a note’s first save, choose **Attach file** below the editor. Pick a nonempty sample file and keep typing. The progress bar counts bytes acknowledged by the server. You can choose **Cancel transfer** any time before finalization begins. Keep the tab open until **Attached** appears. A manual save keeps the editor open during the transfer. Reload the reading page in another profile to see the attachment. Download only files you trust. Folio does no malware scanning.

Owners and editors can upload. Only the initiating writer with current edit access can send the next chunk, finish or cancel. Readers can download completed files. Owners can open **Remove…** on the reading page and confirm **Remove file**. Deleting a note also deletes all its files and pending transfers. Files belong to the notebook and stay when the uploader leaves.

- The local example accepts eight files per note including pending transfers. The default maximum per file is 8 MiB. Set `FOLIO_FILE_MIB=16` before starting the server to change it. Choose a whole number from 1 to 32. The limit applies when each transfer starts.
- Each request carries at most 256 KiB of file data outside Live. The server checks the exact offset and size. SQLite stores private parts as Base64 text, adding roughly a third to their size. Base64 provides no encryption. Protect the database and its backups. Downloads assemble one bounded file in memory.
- Cancelling removes the parts. If the connection or access is lost, abandoned transfers expire after 15 minutes without a successful chunk. A worker sweeps at startup and every minute, up to four transfers per sweep. Deletion removes rows without securely erasing disk pages or backups.
- Finalization publishes a complete file in one transaction. The browser can repeat that step once after a lost reply. If the result is still uncertain, check the note before starting over. Other steps are never replayed automatically.

### Larger files in private object storage

For a deployment that needs larger transfers, use a private bucket and reserve an opaque object key for each upload. After the same access checks, issue a short-lived upload grant limited to that key and size. Send parts directly from the browser to storage. Verify the stored length, checksum and immutable object version on the server, recheck access and publish a reference in a transaction. Expire grants, abort abandoned multipart uploads and reconcile unused objects. Authorize each download before issuing a short-lived link, or proxy the download when access must be checked at request time. A signed link can remain usable until expiry. This example uses SQLite and needs no bucket or cloud credentials.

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

Use `chapter-02.1` and `folio-02` for the notebook index, `chapter-03` and `folio-03` for writing, `chapter-04` and `folio-04` for SQLite, `chapter-05` and `folio-05` for Markdown, `chapter-06` and `folio-06` for search, `chapter-06.1` and `folio-idle` for autosave, `chapter-07` and `folio-private` for private notebooks, `chapter-08` and `folio-live` for Live preview, `chapter-09` and `folio-sharing` for shared notebooks, `chapter-10` and `folio-together` for editing together, `chapter-11` and `folio-files` for attachments, `chapter-12` and `folio-recovery` for recovery, `chapter-13` and `folio-operations` for PostgreSQL, or `chapter-14` and `folio-render` for deployment. The [chapter plan](https://github.com/hegyessy/zev/issues/111) tracks the app and its lessons.

The draft `tutorial` branch carries the Ze’ev documentation site. To preview it alongside the app, run these commands from the app directory in another terminal.

```sh
git worktree add --detach ../folio-guide origin/tutorial
cd ../folio-guide/docs/site
bin/zev server --port 4080
```

Visit [the first chapter](http://127.0.0.1:4080/docs/folio-first). The website uses its own checkout. Your notebook continues to use the published packages.
