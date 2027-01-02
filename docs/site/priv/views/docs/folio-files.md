A ferry company sends you a timetable. You want to attach it to “Crossing” and keep writing while it uploads. Your co-writer should be able to download the complete file. A half-finished copy should stay private.

Start in `folio/` after [editing together](/docs/folio-together). Stop the server with `q().` and back up your database. Keep the same writers, packages and database path. Use sample files on a trusted computer. Compare your work with [chapter 11](https://github.com/hegyessy/zev-notes/tree/chapter-11).

## Keep unfinished files private {#store}

A **chunk** is one piece of the original file. Folio sends 256 KiB at a time, with a smaller last piece when necessary. A 3 MiB file needs twelve requests for the bytes. A separate request starts the transfer and another finishes it. Neither the note form nor the Live preview carries the file.

Create the part model. A row holds one chunk, the attachment it belongs to and its **offset**, the number of bytes before that chunk. SQLite is private to the application. Ze’ev’s text fields expect UTF-8, so encode arbitrary bytes as Base64 before storing them. This adds about a third to the size. Anyone with the database can decode the contents.

@snippet folio_files_part "src/folio_part.erl"

Create the attachment model. A transfer starts with a random identifier, the signed-in writer, a note ID and the expected size. The filename is a display label. Folio never uses it as a disk path. A positive deadline marks a temporary file. Zero means the file is ready.

@snippet folio_files_model "src/folio_file.erl"

Follow `part/1` through a request. Check the writer and deadline. Accept only the exact next offset and expected byte count. Store the part and advance the count in one transaction. A repeated chunk cannot append a second copy.

<details class="explainer"><summary>What if the connection drops just as the last request succeeds?</summary><p>The server may already have committed the file. Finishing is <strong>idempotent</strong>. Repeating it for this transfer as the same authorized writer returns the same attachment. The browser tries that step once more after an uncertain reply. If the result is still unclear, open the saved note in another tab before uploading again.</p></details>

Create a cleanup worker. The supervisor starts this process with the app. The expression `self() ! sweep` sends a message to the process itself. After each sweep, the worker schedules another one a minute later. It removes at most four expired transfers at a time. A transfer expires 15 minutes after it starts or receives its last successful chunk. Closing a tab, losing access or stopping the server may leave parts until a later sweep.

@snippet folio_files_cleanup "src/folio_cleanup.erl"

## Check each request {#routes}

Replace the note store. A file belongs to its note. Check the current role, look up the note in its own notebook and find the file under that note. Keep these steps in one snapshot for a download and one transaction for a change. Removing a note deletes its completed files and unfinished transfers in the same transaction.

@snippet folio_files_store "src/folio_notes.erl"

Replace the routes. Owners and editors can upload. Only the initiating writer with current edit access may continue, cancel or finish a transfer. Readers can download completed files. Only the notebook owner can remove one. A copied address alone grants no access.

@snippet folio_files_app "src/folio.erl"

## Show progress and cancel {#editor}

Replace the editor template. Keep the file picker outside the form that owns the draft. A new note needs its first save before it has an address for attachments.

@snippet folio_files_editor "priv/views/editor.mustache"

Replace the autosave script. Look for the `folio:created` event after a first save. The file controls can now use the new address. During a transfer a manual save stays on the editor page.

@snippet folio_files_autosave "priv/static/autosave.js"

Create the transfer script. Each ordinary HTTP request sends the session’s CSRF token in a header. The browser waits for confirmation of one part before sending another. Show progress using the number of bytes the server accepted. **Cancel transfer** interrupts the request and asks the server to remove the temporary rows. Once finalization begins, wait for the result.

@snippet folio_files_script "priv/static/files.js"

Replace the reading and deletion templates and the stylesheet. The reading page lists only finished attachments. Folio serves them as downloads with caching disabled. Open only files you trust. This tutorial does no malware scanning.

@snippet folio_files_note "priv/views/note.mustache"

@snippet folio_files_delete "priv/views/delete.mustache"

@snippet folio_files_css "priv/static/site.css"

## Try a transfer {#check}

Replace the tests. The attachment test interrupts a transaction before publication, retries a finish and checks that cancellation, expiry and note deletion remove the parts.

@snippet folio_files_tests "test/folio_tests.erl"

Run `bin/zev build`, then `bin/zev test`. Expect thirteen tests to pass. Add the two tables with the server stopped. Skip seeding and keep your existing writers.

@snippet folio_migrate "Terminal · folio/" terminal

Start `bin/zev server --port 4000 --no-reload`. Open [Folio](http://127.0.0.1:4000/) in the two profiles from chapter 10. Turn on JavaScript for uploads.

1. As `owner`, edit “Crossing”. A local transfer can finish quickly. Set the upload speed to about 1 Mbit/s in the browser’s developer tools. You may need a custom network profile. Choose **Attach file** below the draft and select a sample file between 3 and 6 MiB. A 3 MiB sample should take about 25 seconds.
2. Type a sentence and wait for **Saved**. While the transfer is still running, choose **Cancel transfer**. Check that the sentence survives a reload and the file is absent.
3. Restore normal network speed, attach the file again and wait for **Attached**. As Lee, reload the reading page in the shared notebook. Download the file and compare it with the original.
4. Keep Lee’s download address. As the owner, open the reading page, expand **Remove…** and choose **Remove file**. Try the address again as Lee. Expect “File unavailable.” Removing a file cannot recall an earlier download.

Stop the server with `q().`. Keep backups private. Deleting rows does not securely erase old disk pages or backups.

## Plan for larger files {#storage}

The local example allows eight files per note, counting unfinished transfers. Each file can contain up to 8 MiB by default. For a 16 MiB limit, start the server with `FOLIO_FILE_MIB=16 bin/zev server --port 4000 --no-reload`. Choose a whole number from 1 to 32. The server checks the limit when each transfer starts. The chunk size stays the same. A download assembles one bounded file in memory.

For larger files, a deployment can keep the same authorization rules and move bytes to private object storage. Reserve a unique object key for the writer and note. Issue a short-lived upload grant for that key and enforce the size limit. The browser sends parts directly to storage. Before publishing, verify the immutable object version, length and checksum with the storage service and check the writer’s access again. Commit the reference to the note. Clean up expired reservations, abandoned multipart uploads and objects with no committed reference.

Check the current reader’s access before issuing a short-lived download link. A link can work until it expires. If revocation must take effect on every request, serve downloads through an authorized application route. This chapter runs entirely on SQLite.

Next, [recover a draft and restore a version](/docs/folio-recovery).
