Save a display name for this browser and show an error beside an invalid name. `zev:browser()` checks the origin and [CSRF token](/docs/glossary#csrf) on submission. `zev_form` converts submitted fields. Your page decides which names to accept and when to save.

## Add it {#add}

In a fresh [generated app](/docs/getting-started) named `fieldnotes`, stop the server and run `bin/zev add sessions --dry-run`, then `bin/zev add sessions`. This declares the session and CSRF dependencies and adds both to `applications` in `src/fieldnotes.app.src`.

For manual setup, add `zev_session` and `zev_csrf` to `applications` yourself and include these dependencies.

@snippet form_dependencies "rebar.config · add inside deps"

Group the [`zev:get` and `zev:post` routes](/docs/routing#post) behind `zev:browser()`. This short module keeps just the home page and form. If you are following the Fieldnotes tutorial, use [the full application module](/docs/fieldnotes-forms#page) to keep your earlier routes.

@snippet form_app "src/fieldnotes.erl"

## Use it {#use}

Create the page and template. GET shows the saved name. POST checks the submitted name.

@snippet form_page "src/fieldnotes_preferences_page.erl"

@snippet form_template "priv/views/preferences.mustache"

From `fieldnotes/`, run `bin/zev server --port 4000`. Open [preferences](http://127.0.0.1:4000/preferences). Submit a blank name to see the error. Save `Ada` and reload. The name stays in the input. This example keeps sessions in memory, so restarting the app clears the name. To keep it across app restarts, use a [Redis or Valkey session store](/docs/sessions#redis).

`fields/0` maps the browser's `name` field to `display_name` in Erlang. `zev_form:cast/2` converts declared fields and collects errors. It ignores undeclared fields. The page trims the text, checks its length and saves the name in the session only when both checks pass.

When input is invalid, `zev_form:data/2` prepares the entered values and errors for the template. The page renders it again with status 422. After a successful save, it redirects to `/preferences`, so refreshing does not resubmit the POST.

Keep the hidden `csrf` field. `zev:browser()` compares it with the session's token and removes it from `Fields` before calling `post/1`. For [JSON requests](/docs/sessions#use), send the token in the `X-CSRF-Token` header. Supplying it in both places fails with 403.

For a [generated resource](/docs/cli#generate-resource), edit `priv/views/NAME/fields.mustache` to change both the create and edit forms. Each surrounding template keeps its own action, CSRF token and submit button. The edit form also carries the [original revision](/docs/models#record-form).

By default `zev_form:cast/2` treats a missing field as blank. That gives empty text, `null` for a nullable type, or an `invalid_type` error for an integer or boolean. Browsers omit unchecked checkboxes. Use a select that submits `~"true"` or `~"false"`, or give the checkbox `value="true"` and supply `~"false"` on the server when absent. A hidden input with the same name would send a duplicate when checked.

### Check or save in place {#feedback}

`zev_web` includes an optional script for ordinary forms. Add `static => #{include => [fun zev_enhance:assets/0]}` to the app settings. Preserve other static options. No live process is needed.

@snippet form_feedback "priv/views/preferences.mustache · form with feedback"

Add a separate POST at `/preferences/check` behind the same browser and access checks. Validate without saving and return the form as HTML. Give the form and each `output` a stable, unique ID in both responses. After typing pauses, the script copies just the matching output text. Save still submits normally and must validate again.

For repeated edits, add `data-zev-submit="inline"` to the form. After the write call `zev_enhance:saved(Ctx, Location, Render)`. Without the script this redirects. For an inline save the zero-argument function returns the form HTML for the exact saved values. Return the same form with 422 for errors or 409 for a conflict.

For [revision-checked edits](/docs/records), mark the hidden revision input with `data-zev-revision`. Only a confirmed save updates it. A preview, a notification from a [live component](/docs/live-components#components) or a lost reply leaves the draft and its original revision together.

### Offer a value to a field {#choices}

The same `zev-forms.js` script can fill a field even when the form submits normally. Give the field an ID. Put that ID in `data-zev-choices-for` on the container around its suggestions.

@snippet form_choices "priv/views/book.mustache · author field and suggestion"

Choose the poet. The script adds the missing option, selects it and focuses the field. Save sends `author_id=3`. With a text input, the button value fills the field directly. A changed value triggers the usual `input` event. Always validate the choice on Save.

The page can also [place a live component](/docs/live-components#components) inside the container. Keep the field and container on the ordinary page. Render each result with `?Button(zev_enhance:choice(~"person", Id), Label)`. Only activating a button edits the draft. Refreshed results leave it alone.

Keep the native form usable if the script is unavailable. Once the script finds the field and attaches a listener, it marks the container with `data-zev-choices-ready` so your stylesheet can reveal the buttons.

### Preview a transfer {#operations}

A transfer changes a category and adds a history entry. The [ledger form](https://github.com/hegyessy/zev/blob/main/experiments/ledger/ledger_form.erl) uses ordinary functions for this operation. For an editor that needs a record's defaults and revision, use [model binding](/docs/models#record-form).

On a Live change, call `Form = ledger_form:transfer(Params)`. It uses `zev_form:cast/2` for the direction, category ID and amount text. A local function converts `15.50` to `1550` cents using digits alone. Use the typed `attributes` for calculations only when `errors` is empty. Render `ledger_form:transfer_data(Form)` with an escaping template. Typing `15.555` leaves that text visible with an error on `amount`. Repeated scalar values fail conversion.

The goal form shares the cents conversion. With `partial => true`, an omitted date stays absent and empty text clears it to `null`. A supplied date needs a positive amount. Check the combined values before saving a partial edit.

On submit, pass the fresh fields and the server session's identity to [ledger_transfer:submit/3](https://github.com/hegyessy/zev/blob/main/experiments/ledger/ledger_transfer.erl). It calls the same validator again. Inside one transaction it checks the session generation, restricts rows to that owner, checks current funds and writes both records. A preview grants no permission to save. Try both forms with the [offline ledger example](/docs/database-operations#opening-balances).

## Limits {#limits}

`zev_http:form/1` parses URL-encoded forms. It returns 400 for malformed input, duplicate names or more than 128 fields, 413 for bodies over 64 KiB and 415 for missing or unsupported content types. To lower the limits for a small form, use `zev_http:form(Ctx, #{max_bytes => 4096, max_fields => 8})`. The listener and CSRF middleware run first. Configure the middleware through `sessions => #{form => #{max_bytes => 98304, max_fields => 160, list_fields => [~"tags"]}}` in your browser configuration, or pass the same `form` option directly to `zev_csrf:middleware/1`. The listener body limit still applies.

Read the parsed map from `state.form` on protected routes. With these options, one or more `tags` values produce a list in wire order. An absent field stays absent. Other names must be unique. The middleware removes the reserved `csrf` field and rejects a form token combined with a header token. The same parser options work with `zev_http:form/2` outside the middleware. For uploads, see [live components](/docs/live-components).

Casting saves nothing and grants no permission. Validate your application rules and check access before writing. Never persist a form with non-empty `errors`.

Use `zev_form:cast(Fields, Input, #{partial => true})` when omission means “keep the stored value”. Merge converted attributes with the stored record and validate the result before saving. For redisplay, combine stored and submitted `values` so untouched fields remain visible.

<details class="explainer"><summary>Try a complete form and a partial edit in the Erlang shell</summary>
<p>At the server prompt, try these expressions in order. The complete form keeps the typed text <code>002</code> while converting it to the integer <code>2</code>. The partial edit changes only the age and keeps the stored checkbox selection on screen.</p>
<div class="code-block"><div class="code-label">Erlang prompt · fieldnotes/</div><pre tabindex="0"><code>{{data.snippets.form_cast}}</code></pre></div>
<p>Expect <code>{1, false}</code>. The partial edit has one attribute, and the undeclared <code>owner_id</code> never entered the complete form's attributes.</p></details>

Two tabs changing the same session can produce a 409 conflict. Show the current state and let the visitor decide what to submit again. A request that only reads the session is not affected; see [overlapping requests](/docs/sessions#overlaps).

## Go further {#next}

- [Write and edit notes](/docs/folio-writing) keeps a draft when two tabs save different edits.
- [Fieldnotes: an ordinary form](/docs/fieldnotes-forms) builds and tests this preferences page.
- [Sessions](/docs/sessions) covers what a session remembers, expiry and durable storage.
- [Models](/docs/models#record-form) binds one form to a new or saved record and checks for competing edits.
- [Sign in](/docs/auth) adds accounts on top of sessions.
- In an Erlang shell, `h(zev_form).` has the full conversion contract.
