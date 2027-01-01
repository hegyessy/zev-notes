Use [`zev:get`](#route-helpers) to show a page and [`zev:post`](#post) to handle a submission. Each route in `routes/0` connects a method and path to the code that answers the request. [Path helpers](#paths) build addresses for links and redirects.

## Add it {#add}

### GET route helpers {#route-helpers}

Start with the greeting from [Your first app](/docs/getting-started). Enter `q().` to stop the server. In `fieldnotes/`, create `priv/views/about.mustache` containing `<h1>About Fieldnotes</h1>`. Replace only `routes/0` in `src/fieldnotes.erl`.

@snippet routes "src/fieldnotes.erl · routes/0"

Both greetings use `priv/views/hello.mustache`. In `/hello/:name`, `:name` captures one part of the path. Choose `zev:get/2` or `zev:get/3` based on what the page needs.

| Route | What happens |
| --- | --- |
| `zev:get(Path, Template)` | `/about` renders a template in the layout. Omit the file extension. The generated layout leaves the tab title blank. Set it with `zev:get(~"/about", ~"about", #{title => ~"About"})`. |
| `zev:get(Path, Template, Map)` | `/welcome` always says “Hello, everyone.” The map supplies `{{data.name}}`. |
| `zev:get(Path, Template, Load)` | `/hello/Ada` says “Hello, Ada.” Ze'ev calls `Load(Ctx)` after middleware on each request. Return a map. |
| `zev:get(Path, Handler)` | The handler returns a response. The home page uses a [page module](/docs/views#module). The health check returns JSON. |

For routes that change state, use `zev:post/2`, `zev:put/2`, `zev:patch/2` or `zev:delete/2`. Each accepts a binary path and a handler that takes one request context. Use [browser middleware](/docs/sessions) for session-backed forms.

A fixed map is built when `routes/0` runs, even during inspection. Put database lookups inside the callback. A template can also read `{{params.name}}` [without a callback](/docs/small-sites#another).

Create the health handler in `src/fieldnotes_api.erl`.

@snippet api "src/fieldnotes_api.erl"

In `fieldnotes/`, run `bin/zev routes`, then `bin/zev test`. The original greeting test should pass. Run `bin/zev server --port 4000`. Check [the fixed greeting](http://127.0.0.1:4000/welcome), [Ada’s greeting](http://127.0.0.1:4000/hello/Ada) and [the health check](http://127.0.0.1:4000/health). Expect `{"status":"ok"}` from the last one.

## Use it {#use}

### Protect a POST route {#post}

The [Forms example](/docs/forms#add) uses GET to show a name and `zev:post/2` to save it. Use that guide’s setup, page and template for this separate app. `zev_web:group/2` puts both routes behind `zev:browser()` for sessions and [CSRF protection](/docs/glossary#csrf). The home page stays public.

@snippet form_app "src/fieldnotes.erl · preferences example"

`Preferences` dispatches to the page’s `get/1` or `post/1`. Or use a [plain function returning a response](/docs/views#handlers), such as `zev:post(~"/preferences", fun save_name/1)`.

For a handler function, `zev:get(Path, Handler)` produces `{get, Path, Handler}`. Mix helpers and tuples in one list. Use `{get, Path, Middleware, Handler}` for [route-specific checks](/docs/middleware#use) or `{put, Path, Handler}` for another method.

### Read the request {#context}

The handler receives a map describing one request, called the context.

@snippet context "Erlang · the context for GET /hello/Ada"

`zev_http:param(~"name", Ctx)` reads a captured value from `params`. Ze'ev decodes it once and preserves the bytes. For example, `%FF` gives `<<255>>`. Before using a parameter as UTF-8 text or JSON, check that `unicode:characters_to_binary(Value)` returns a binary. Return 400 for an `error` or `incomplete` tuple. `state` holds values from middleware.

### Answer {#responses}

A handler can set a status, add a header or redirect the browser.

@snippet responses "Erlang · alternative return values"

For HTML, use [`zev:render(Ctx, Template, Data)`](/docs/views#handlers) or [`zev:html(Ctx, Tree)`](/docs/html#handler). To redisplay an invalid form with status 422, pass the status after `Ctx`, as in `zev:render(Ctx, 422, ~"preferences", Data)`.

### Read the query string {#query-strings}

`/members?q=Ada` matches `/members`. Parse the query in your handler.

@snippet query "src/fieldnotes_members_page.erl · get/1"

Values arrive as binaries, with a plus sign already turned into a space. A stray `&`, as in `/members?q=Ada&`, is ignored. Repeated keys are rejected unless you ask for them with `zev_http:query(Ctx, #{duplicates => list})`.

### Path helpers for links {#paths}

Register a pattern with `zev:get(fieldnotes_paths:member_pattern(), Handler)`. Build each link from the same pattern.

@snippet path_helpers "src/fieldnotes_paths.erl"

`fieldnotes_paths:member(~"Ada Lovelace")` returns `~"/members/Ada%20Lovelace"`. Pass unencoded values to `zev_router:path/2`. For a hosting prefix, pair `zev_router:prefix/2` at registration with `zev_router:path/3` for links. Try [both in the shell](/docs/libraries#router).

A [generated member resource](/docs/cli#generate-resource) already has `fieldnotes_member_paths:pattern(show)` for the route and `fieldnotes_member_paths:show(42)` for a link or redirect.

### Serve files created after startup {#downloads}

Register `/exports/:job/:file` and `/exports/:job/:year/:month/:file` with one handler for `summary.csv` and `2026/10/report.csv`. Check access to the job, then look up the captured pieces in its published files. Return 404 for a missing entry. For arbitrary folder depths, use a file ID. `*file` matches the literal text `*file`.

## Limits {#limits}

Literal segments win from left to right regardless of declaration order. A parameter is tried if the literal path cannot complete. Method selection follows path matching. With GET `/members/new` and POST `/members/:id`, POST `/members/new` returns 405.

| Request | Result |
| --- | --- |
| HEAD without an explicit HEAD route | Falls back to GET when available and sends no body |
| OPTIONS for a known path without an OPTIONS route | 204 with `Allow` |
| Unsupported method for a known path | 405 with `Allow` |
| Well-formed path with no matching route | 404 |
| Malformed path | 400 |

In route declarations and path helper patterns, literal segments cannot contain a space, `?`, `#` or `%`. Pass these characters in a parameter value so the helper encodes them.

Paths are case-sensitive. Trailing and repeated slashes matter. One parameter captures one nonempty segment. The router has no wildcards, optional segments or automatic slash redirects. Duplicate shapes for one method fail at startup, even with different parameter names. The router rejects encoded slashes, backslashes, control bytes and dot segments. Paths allow 8192 bytes and 128 segments.

By default, `zev_http:query/1` reports 414 above 8192 bytes and 400 for more than 128 fields, duplicate keys or malformed encoding.

## Go further {#next}

- [Serve a note in Folio](/docs/folio-first#route) follows a request into a handler.
- [Start Fieldnotes](/docs/fieldnotes-start) connects your first generated page to a real address.
- Use [`zev_live:components/2`](/docs/live-components#components) to add live updates to an existing route.
- In the Erlang shell, try `h(zev, get, 3).` and `h(zev, post, 2).` for the route helpers.
