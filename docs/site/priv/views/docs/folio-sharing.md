Keep your notebook open while a friend joins. Their name should appear beside yours. Ask your friend to open their own notebook in a second tab. Only their name should appear there.

Start with [chapter 8](/docs/folio-live) and its two local writers, `owner` and `lee`. Stop the server with `q().`, stay in `folio/` and back up the database. Keep using sample text on a trusted computer. You can compare your work with [chapter 9](https://github.com/hegyessy/zev-notes/tree/chapter-09).

## Store an invitation {#invite}

Share the whole notebook, including future notes. A reader can browse and search. An editor can also create and change notes. Only the owner can delete notes or manage access.

Add this dependency immediately after `{deps, [` in `rebar.config`. Keep the comma. The `zev_channels` package supplies a helper for tracking people who are connected.

@snippet folio_share_dependency "rebar.config · first dependency"

Chapter 8 already installed `zev_channels` through Live. We now use it directly. If rebar3 reports that the dependency is “locked at a lower level”, it is describing that earlier path in `rebar.lock`. Keep the locked 0.15.0 version for this exercise.

Replace the application description to start it with Folio.

@snippet folio_share_apps "src/folio.app.src"

Create the sharing module. A **membership** is one database row connecting a notebook and a writer. We join their names with a colon to make a unique key. Writer names cannot contain a colon. The invitation goes to an existing account under **Sharing**. There is no email to send or link to forward.

@snippet folio_share_model "src/folio_share.erl"

Read `change/3` from the top. The signed-in name comes from the session. When inviting, that name identifies the owner. When accepting, it identifies the recipient. The owner chooses the role. An invite expires after 24 hours. Only acceptance sets the deadline to zero, so an unanswered invitation never grants access. A revision check stops an older form from accepting a renewed offer.

## Check the notebook and role {#access}

Create the access module. We carry two names together in the tuple `{Writer, Book}`. A **tuple** groups values in a fixed order. In the pattern `{Name, Name}`, both positions must match the same value. That writer owns the notebook.

@snippet folio_share_access "src/folio_access.erl"

Replace the note store. Follow one edit through `update/4`, `change/5` and `write/3`. The request may have waited for a database connection. Check the permission again inside the same transaction that saves the note. A read checks access in the same snapshot that supplies the notes.

@snippet folio_share_store "src/folio_notes.erl"

<details class="explainer"><summary>Why wait for a database connection?</summary><p>Presence and preview can check access at the same time. The default pool has one connection. A second check that gives up immediately can end a valid preview. We allow up to 500 milliseconds to borrow the connection. If the database stays unavailable, <code>current/1</code> returns false. Live ends the component because we cannot confirm access.</p></details>

## Track connected writers {#presence}

Create a **gen_server**, an Erlang process that handles one message at a time and keeps state between messages. This one holds a map of connected tabs. A **PID** identifies a process. We take the caller’s PID from the server call. Each connected presence component has its own process, so two tabs get separate entries.

@snippet folio_share_room "src/folio_room.erl"

A **monitor** asks Erlang to send a `'DOWN'` message when a process stops. The presence helper uses that message to remove the right entry. The expression `Pid ! changed` sends just the atom `changed` to a process in that notebook. Each recipient can then ask for a fresh list. `lists:usort/1` sorts the names and removes duplicates.

Create the Live component. The first page render has no connection yet. Join only on the connected mount. This keeps a request without JavaScript from leaving a name in the list.

@snippet folio_share_people "src/folio_people.erl"

Replace the routes. The application starts the room under its supervisor, the process that restarts it if it stops. The notebook index and reading page show one Live component. The editor shows two. Each has an authorization function that checks the current role while the page is open.

@snippet folio_share_app "src/folio.erl"

## Keep links in the right notebook {#pages}

Replace the layout and create the sharing page. Each form submits a single decision. Accepting and leaving use the owner’s name. Changing a role and revoking use the member’s name.

@snippet folio_share_layout "priv/views/layouts/site.mustache"

@snippet folio_share_view "priv/views/sharing.mustache"

Replace the next four templates. The prefix `state.base` is empty in your own notebook at `/`. When visiting `/books/owner/`, it is `/books/owner`. Follow that prefix through a search, a tag link, an edit and a return to the notebook.

@snippet folio_share_home "priv/views/home.mustache"

@snippet folio_share_note "priv/views/note.mustache"

@snippet folio_share_editor "priv/views/editor.mustache"

@snippet folio_share_delete "priv/views/delete.mustache"

Replace the stylesheet and both scripts. Keep the same prefix when requesting a preview or changing the address after the first autosave. When Live reports that access ended, show the editor, pause saving and leave the draft available to copy. A temporary disconnect can still use the ordinary preview route.

@snippet folio_share_css "priv/static/site.css"

@snippet folio_share_preview "priv/static/preview.js"

@snippet folio_share_autosave "priv/static/autosave.js"

## Try two browser profiles {#check}

Replace the tests. To test expiration without waiting a day, one test sets a deadline in the past. It then tries to accept the old invitation after the owner renews it.

@snippet folio_share_tests "test/folio_tests.erl"

Run `bin/zev build`, then `bin/zev test`. Expect eleven tests to pass. Add the memberships table to the same database with the server stopped. Skip seeding and keep the writers from chapter 7.

@snippet folio_migrate "Terminal · folio/" terminal

Start `bin/zev server --port 4000 --no-reload`. Open [Folio](http://127.0.0.1:4000/) in two separate browser profiles so each has its own session. Use JavaScript for this exercise.

1. Sign in as `owner`. Keep the notebook open and open **Sharing** in a second tab. Invite `lee` as a reader.
2. Sign in as `lee` in the other profile. Open **Sharing**, choose **Accept** and follow **owner’s notebook**. Look for **Here now · lee, owner** in both profiles. Lee can search and read, but there is no **New note** link. In Lee’s profile, open the **Folio** link in a new tab. Check that only Lee appears there. Return to the shared notebook.
3. Refresh **Sharing** as the owner and choose **Make editor**. Wait for Lee’s page to report the change and reload it. As Lee, create a note and wait for **Saved**. Refresh the owner’s notebook to see it.
4. Leave the editor open. As the owner choose **Make reader**. Check that Lee can copy the draft and saving has stopped. As Lee, copy the draft and choose **← Notebook**. Wait until both names appear again. As the owner choose **Revoke**. Lee’s name should disappear. Reloading the shared address should give “Page not found”.

Presence covers connected notebook, note and editor tabs on one server. Closing the last tab removes the name once the server detects the disconnect. A role change cannot recall text already displayed. Two writers saving the same note still use revision checks. Copy any conflicting draft before reloading.

Stop the server with `q().` when finished.

Next, [edit a note together](/docs/folio-together) and resolve overlapping drafts.
