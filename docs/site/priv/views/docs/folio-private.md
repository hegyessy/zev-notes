Open a note in one browser, then paste its address into a second browser signed in as someone else. The second writer should see “Page not found”. Their search results should only include their own notes.

Start from [Save after a pause](/docs/folio-autosave). Work in `folio/` on a trusted computer with Erlang/OTP 28 and a POSIX shell. Stop the server with `q().` and back up the closed database before changing it. Leave `ZEV_DATABASE` unset for the default `data/folio.sqlite3`, or keep the same custom path throughout. You can compare your work with [chapter 7](https://github.com/hegyessy/zev-notes/tree/chapter-07).

## Give existing notes an owner {#owner}

All previous notes belong to the local writer named `owner`. Only the person running the app from the terminal can create this account. If you create `lee` first, Lee gets an empty notebook. The old notes wait for `owner`. This assumes the previous notebook belonged to one person. If it held several people’s work, separate it with them before upgrading.

Replace the note model. The default fills in the new column for existing rows. An **index** gives SQLite a way to look up one writer’s notes in creation order.

@snippet folio_private_note "src/folio_note.erl"

Replace the database module. Follow `Owner` in `create`, `lookup` and `change`. A create takes the writer from the signed-in request. Editing and deleting look up both the owner and the address inside the transaction before touching tags. A missing note and someone else’s note give the same result.

@snippet folio_private_store "src/folio_notes.erl"

Replace the search module. The owner condition applies to every query, including those that check whether to show **Older** and **Newer**. Keep the tag module unchanged. It gets its notes from these filtered results.

@snippet folio_private_search "src/folio_search.erl"

## Create writers locally {#writers}

Replace the application description to start Erlang’s `crypto` application. Create the password and writer modules, then add the shell script. Wait until the final section to run the commands.

@snippet folio_private_apps "src/folio.app.src"

A **salt** is a fresh random value for each password. PBKDF2 uses the salt and password to compute a value that takes deliberate work to reproduce. We store that value with its salt and settings. Verification repeats the calculation and compares the results. For an unknown name, the app does the same work using a dummy value and always refuses the login.

@snippet folio_private_password "src/folio_password.erl"

The writer model uses permanent, unique usernames. Use 1 to 24 lowercase English letters, digits or underscores, starting with a letter. There is no public registration or password reset. The local command asks for a password twice. Use at least 15 characters and at most 1024 UTF-8 bytes.

@snippet folio_private_writer "src/folio_writer.erl"

The shell script turns off terminal echo and restores it on exit. The `+Bd` flag lets Ctrl-C cancel the prompt without opening the Erlang break menu. Only the name goes on the command line. Erlang’s `-pa` option adds the directories of compiled modules to its search path. The `-s` option calls a function, here `folio_writer:main/0`. The zero means that function takes no arguments.

@snippet folio_private_command "bin/writer"

## Protect every notebook route {#session}

Create the sign-in module. **Authentication** checks who the writer is. **Authorization** decides which notes they can use. Ze’ev keeps a session on the server and gives the browser a cookie that identifies it. After a successful password check, `renew` replaces the session identifier and the form token. Signing out with `clear` retires the session. Both operations take effect through the returned response.

@snippet folio_private_auth "src/folio_auth.erl"

Replace the routes. A **middleware** function runs before the handler. The first, `zev:browser()`, loads the session and checks the origin and token of form submissions. The second, `require/2`, passes the verified name along in `state`. Login uses only the first. Reading, searching, editing, previewing and signing out use both.

@snippet folio_private_app "src/folio.erl"

<details class="explainer"><summary>Why check both the writer and the revision?</summary><p>The writer determines which notebook to open. The revision tells us whether a note changed since the editor opened it. Even a correct revision cannot give Lee permission to edit a note owned by someone else.</p></details>

## Show who is signed in {#pages}

Replace the layout and create the login page. Sign out changes the session, so use a POST form with a token. Try reaching both fields and the submit button with Tab.

@snippet folio_private_layout "priv/views/layouts/site.mustache"

@snippet folio_private_login "priv/views/login.mustache"

Replace the delete page, stylesheet and autosave script. If a save is refused, keep the words in the editor and stop sending changes. A different writer may have signed in using another tab.

@snippet folio_private_delete "priv/views/delete.mustache"

@snippet folio_private_css "priv/static/site.css"

@snippet folio_private_idle "priv/static/autosave.js"

## Try two notebooks {#check}

Replace the tests. Look at `privacy_test_` to see two independent clients and `expiry_test_` to see how to use a short timeout just for a test. The trailing underscore marks an EUnit test generator. It returns instructions for running the test.

@snippet folio_private_tests "test/folio_tests.erl"

Run `bin/zev build`, then `bin/zev test`. Expect nine tests to pass. With the server still stopped, apply the schema changes. Expect “Schema is up to date.” Skip seeding so previously deleted examples stay deleted.

@snippet folio_migrate "Upgrade your notebook"

Run each command separately. Choose a different throwaway password for each writer and type it again at the second prompt. Expect “Created writer owner.” and “Created writer lee.” Running either command again prompts twice, then reports “That writer already exists.” The existing account stays unchanged.

@snippet folio_private_create "Create two writers"

Run `bin/zev server --port 4000 --no-reload`.

1. Open [Folio](http://127.0.0.1:4000/), sign in as `owner` and check your earlier notes. Create a note titled “Window seat”, tag it `journey` and wait for **Saved**. Copy the edit address.
2. In a separate browser profile, sign in as `lee`. Expect an empty notebook. Paste the copied address. Expect “Page not found”. Search for the title and tag. Neither should find the note.
3. Back in the first profile, leave the editor open. Open the notebook in another tab in that profile and choose **Sign out**. Type in the original editor and pause. The save should be refused. Copy any text you want to keep before leaving the page.
4. Sign back in as `owner`. The last saved version should still be there. Sign out, close the tabs and stop the server with `q().`.

Sessions end after 30 minutes of inactivity, eight hours in total or a server restart. Signing out ends this session. It cannot erase an open tab, browser history or work already sent to the server. This local exercise keeps notes in plain text and has no sign-in rate limit. Use sample text and keep the server on your own computer.

Continue with [Preview a draft with Live](/docs/folio-live).
