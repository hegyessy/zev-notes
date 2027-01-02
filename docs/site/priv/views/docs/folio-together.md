Two writers are planning a ferry trip. One changes the heading while the other adds a time. Both edits should survive. If the writers choose different times for the same boat, let them decide which time to keep.

Start in `folio/` after [sharing a notebook](/docs/folio-sharing). Stop the server with `q().` and keep the same database and writers. This chapter uses the existing packages and tables. Compare your files with [chapter 10](https://github.com/hegyessy/zev-notes/tree/chapter-10).

## Read the current revision {#read}

A **revision** identifies a saved version of a note. Treat it like a label. You can check whether two labels match, but sorting the labels cannot tell you which came first. When saving, the writer supplies the label they started with. If it has changed, Folio returns HTTP 409, meaning the write conflicted with a newer version.

Replace the store module. Follow `current/2` to the snapshot. This read is for an open editor, so it checks for edit permission inside the snapshot. Readers still use `find/2` for the ordinary reading page.

@snippet folio_together_store "src/folio_notes.erl"

Replace the routes. The new `/current` request sends the revision and the form’s CSRF token. It uses POST so it goes through the same browser checks as a save. It reads without writing. If the label matches, return just that label. Otherwise send the current title, tags, Markdown and revision together. Keep the response out of browser caches.

@snippet folio_together_app "src/folio.erl"

Notice where `folio_room:edited/1` runs. The store has already committed the change. A failed write gives other editors no reason to refresh.

## Group changes by notebook {#notify}

Replace the room module. A **cast** sends a message to the server without waiting for a reply. The room handles each cast in turn. On the first edit it uses `erlang:send_after/3` to send itself a message in 500 milliseconds. The `Waiting` map records which notebooks already have a timer. Ten saves in this interval need only one reminder for that notebook.

@snippet folio_together_room "src/folio_room.erl"

Replace the presence component. Each reminder changes a small marker in the page. Joining after a disconnect creates a fresh marker too. Connected editors use it as a hint to check their own note. No draft text travels in the reminder.

@snippet folio_together_people "src/folio_people.erl"

<details class="explainer"><summary>What if two reminders arrive in the wrong order?</summary><p>Neither reminder contains a version to apply. Each asks the editor to read the latest saved note. A tab starts at most one read every 750 milliseconds and waits for it to finish before starting another. Starting a save changes a local counter. A read that began before that save cannot replace the result. A reconnect checks for missed changes.</p></details>

## Compare three versions {#compare}

Replace the editor template and stylesheet. The hidden section above the draft gives the writer a place to compare the saved title, tags and Markdown when two changes overlap. Keep the original fields editable.

@snippet folio_together_editor "priv/views/editor.mustache"

@snippet folio_together_css "priv/static/site.css"

Replace the preview script. A remote change to the Markdown refreshes a visible preview. A conflict brings the source back into view. Neither action simulates a keystroke.

@snippet folio_together_preview "priv/static/preview.js"

Replace the autosave script. Begin with `combine`. It compares the last shared value, your draft and the latest saved value. If yours still matches the starting value, take the saved edit. If only yours changed, keep yours. If you both made the same change, keep one copy.

For a title or a tag list that is the entire comparison. For Markdown, when both bodies changed differently, check each line in the same position. If line counts differ or both writers changed a line differently, pause and ask for a decision. This simple comparison cannot track lines moved to a different position.

@snippet folio_together_autosave "priv/static/autosave.js"

Follow `receive` after a successful comparison. It updates the existing fields, moves the selection with the text and remembers the latest saved revision. A local change still waiting to be saved goes through the two-second timer. The server trims titles and sorts tags. Keep the spelling the writer typed separately so a pause after a comma leaves the separator ready for the next tag. While an input method is composing a character, the editor waits.

A conflict keeps the draft in the editor. **Save my version** uses the revision of the saved copy on display. Another writer might have saved while you were deciding. In that case compare again. An interrupted save with an unknown outcome still stops automatic saving. Copy your draft before reopening the note.

## Try two edits {#check}

Replace the tests. The new test checks that an editor can read a changed note, a repeated check returns just the revision and revocation closes this route too.

@snippet folio_together_tests "test/folio_tests.erl"

Run `bin/zev build` and `bin/zev test`. Expect twelve tests to pass. Start `bin/zev server --port 4000 --no-reload` and open [Folio](http://127.0.0.1:4000/) with JavaScript in two browser profiles.

1. As `owner`, invite `lee` as an editor under **Sharing**. Accept as Lee. If Lee is already a reader, choose **Make editor** as the owner instead.
2. As the owner, create a note called “Crossing”. Type `## Pier` on the first line and `Meet at six` on the next. Wait for **Saved**. As Lee, open the owner’s notebook and edit the same note.
3. Change “Pier” to “East pier” in one profile and “six” to “seven” in the other before the next save. Wait a few seconds. Both editors should show both changes. Try **Split** in a wide window to see the preview follow along.
4. Place the windows side by side and select “seven” in both editors first. Type “eight” in one and “nine” in the other within two seconds. If both show the last time you typed, the saves happened in sequence. Select that time in both windows and try again. One editor should show **Saved version** above its draft. Choose a time, edit the draft and use **Save my version**. This replaces the entire displayed version. Check both editors and reload after the save to verify the result.

The room runs on one server. Writers see saved versions after a pause. An unfinished draft stays in its own tab. Without JavaScript, a stale save still leaves a draft to copy. Stop the server with `q().` when finished.

Next, [attach a file](/docs/folio-files) while you keep writing.
