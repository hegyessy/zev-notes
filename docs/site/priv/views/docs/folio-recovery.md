The ferry time changes while you are writing offline. When you reopen the editor, you need your sentence and your co-writer’s latest timetable. Later you may want to undo a change you both saved.

Continue in `folio/` after [attaching a file](/docs/folio-files). Stop the server with `q().` and back up the database. Keep the same writers and packages. Compare your work with [chapter 12](https://github.com/hegyessy/zev-notes/tree/chapter-12).

## Keep ten earlier versions {#versions}

Create the history model. A row holds a title, the Markdown source, a list of tags stored as text and the original date. The note ID ties it to one notebook. The database gives each row a new ID. Sort those IDs from highest to lowest to put the most recent change first.

@snippet folio_recovery_model "src/folio_history.erl"

In `remember/2`, the slash tells you how many arguments the function takes. The first is the transaction and the second is the note being replaced. `lists:nthtail/2` skips the first few entries and gives back the rest. Here the rest are the old versions to remove. A quiet note can keep ten versions for years. A busy one might replace them in minutes. An autosave counts when the title, text or tags change. Saving identical content leaves the history alone.

Replace the note store. In `replace/3`, record the previous version, replace its tags and save the new note together. Restoring goes through that same function, so the version you just replaced can itself be restored. Attachments remain with the note. Deletion clears the history.

@snippet folio_recovery_store "src/folio_notes.erl"

## Review before restoring {#restore}

Only the owner can read or restore history. That keeps older private text out of a new collaborator’s view. Replace the routes. Both the page and the write check access. The restore request carries the ID of an earlier version and the revision of the current note on the page. The server looks up the old text itself and refuses a stale revision.

@snippet folio_recovery_app "src/folio.erl"

Replace the reading page. Create the history page, then replace the deletion screen. The history page shows escaped source. Each disclosure opens with the keyboard, and its form works with JavaScript off.

@snippet folio_recovery_note "priv/views/note.mustache"

@snippet folio_recovery_history "priv/views/history.mustache"

@snippet folio_recovery_delete "priv/views/delete.mustache"

## Keep a local copy {#local}

A **draft** is the text in the editor. A **saved revision** is a version the server has acknowledged. An **unconfirmed save** could have committed just before a connection failed. Copying the text locally can protect your work in all three situations.

Replace the layout and editor. Load the recovery script on every signed-in page so signing out from another tab can clear copies. Keep the checkbox outside the note form.

@snippet folio_recovery_layout "priv/views/layouts/site.mustache"

@snippet folio_recovery_editor "priv/views/editor.mustache"

Create the recovery script. **Local storage** lets a browser profile keep text across restarts at the same address, including the protocol and port. Each editing page uses its own slot. Look up drafts for the signed-in writer, notebook and note. Until the first save is acknowledged, look under **New note**.

@snippet folio_recovery_drafts "priv/static/drafts.js"

Use only sample text on a trusted device. Anyone with access to the profile or scripts running at this address can read these plain-text copies. A copy expires 24 hours after its last write. Folio prunes expired copies when a signed-in page loads. Signing out with the script running clears Folio copies at this address. Session expiry and revocation cannot erase data on another computer. Clear site data yourself if cleanup fails.

<details class="explainer"><summary>What if the first save reached the server?</summary><p>A new draft gets a random attempt ID. The server combines it with the writer and notebook to choose a repeatable address. An explicit retry of that draft can find an existing note even if its text changed. Follow the link and compare the text before copying over any extra edits. Deleting the note frees that address. Retry only after checking for deletion.</p></details>

## Connect recovery to autosave {#save}

Replace the autosave script and stylesheet. Update the local copy while typing if the writer opted in. Mark an outgoing save as uncertain until the reply arrives. An acknowledgement clears the local copy only when there are no later edits. If the reply never comes, stop sending changes. Reviewing a recovered draft pauses autosave until the writer chooses to save.

@snippet folio_recovery_autosave "priv/static/autosave.js"

@snippet folio_recovery_css "priv/static/site.css"

## Interrupt an edit {#check}

Replace the tests. They repeat a first save, check owner access, try a stale restore and exercise the ten-version limit.

@snippet folio_recovery_tests "test/folio_tests.erl"

Run `bin/zev build` and `bin/zev test`. Expect fourteen passing tests. Add the history table to the existing database with the server stopped. Skip seeding.

@snippet folio_migrate "Terminal · folio/" terminal

Start `bin/zev server --port 4000 --no-reload`. Open [Folio](http://127.0.0.1:4000/) as `owner` with JavaScript enabled.

1. Edit “Crossing” and check **Keep a recovery copy on this device** below the editor. In your browser’s network tools, take this tab offline. Change the departure time. Check for **Local copy kept** or **Save unconfirmed** before closing the tab. If storage failed, copy the text elsewhere.
2. Stop the server with `q().` and start it again with the same command. In another browser profile, sign in as the owner, change the meeting place in “Crossing” and wait for **Saved**.
3. Reconnect the first profile. Sign in again at the same address and reopen the editor. Before typing, expand the local copy and choose **Review draft**. Compare both texts, combine them and choose **Save my version**. Check the result on the reading page.
4. Open **Version history**. Expand an earlier version. In the second profile, save another change. Now choose **Restore this version** in the first profile. Expect **Nothing restored** and the latest text. Review it, expand the version again and restore. The displaced version should now be first in the history.
5. Sign out to clear local copies. A full browser storage area or private browsing can prevent recovery. Keep an independent backup of important work.

Next, [move a notebook to PostgreSQL](/docs/folio-operations).
