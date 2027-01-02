# Maintain the documentation

The [documentation map](../README.md) identifies the authoritative home for each
guide and contributor document. The website is the `zev_docs` application in
`docs/site/`; see its [startup instructions](../site/README.md).

## Where a guide belongs

The site follows the reader's path. Put a page in the first group that fits:

| Group | Holds | Examples |
| --- | --- | --- |
| Start here | Install, first app, day-to-day development | Installation, Your first app, Development |
| Concepts | One idea per page, explained with a working example | Routing, Views, State, Sessions |
| Tutorials | One app growing through tested checkpoints, or a distinct deeper scenario | Fieldnotes, Live member editor, Private todos |
| Deployment | Running the app somewhere other than your laptop | Package a release, HTTPS, Database operations |
| Integrations | Third-party tools working with Ze'ev | Tailwind CSS |
| Reference | Complete, terse lookup | Command line, Libraries, Configuration, Glossary |

Add a topic as a section of an existing page before adding a new page. Planned
pages for Railway and React stay unpublished until the feature
exists and has a tested walkthrough.

## Writing rules

Readers skim. Write for someone new to both Ze'ev and Erlang who wants the answer
quickly.

- Open with what the reader will have at the end, then the steps, each with its
  expected result.
- Keep pages short: Start here pages under about 800 words; concept pages under
  about 600 words per section. Reference pages are complete but terse.
- Use one example per idea. Link to another section instead of repeating it.
- Use a technical term when it names a specific thing. On first use, explain it
  in one plain sentence or link it to the [glossary](http://localhost:8080/docs/glossary).
  Add new terms to the glossary.
- Explain directly. Do not use analogies.
- Describe the current release directly. Keep feature-introduction dates and
  older behavior in release history, rather than adding “since” notices to
  guides. Keep current dependency pins and runtime requirements explicit.
- Keep contributor terminology such as “canonical snippets” out of guide prose.
  Introduce examples as files to create or code to copy, and describe links by
  what they help the reader do.

## Add or update a guide

Site pages take one of two shapes. A **concept page**, in the Concepts group,
teaches one thing in roughly 300 to 600 words: an opening paragraph on what it
is and when to reach for it, then `## Add it`, `## Use it`, `## Limits`, and
`## Go further`. Its snippets are short and illustrative: a small module,
an excerpt of a tutorial file, or a few lines of configuration. They are not
required to be tested. A **tutorial**, in the Tutorials group, builds one
generated app step by step with expected results; its files are the tested
canonical examples. Link each concept page to the tutorial chapter that
exercises it, and the chapter back to the concept page.

The eight `fieldnotes-*` chapters form the beginner journey. Extend that one app
when teaching its pages, live interaction, forms, records, sessions, assets or
packaging; do not generate another per-topic app for the same behavior. Each
checkpoint must keep earlier routes and configuration working. Show complete
files when composition changes, reusing the same page, template and test snippets
as the concept pages. Keep independent examples when they teach a different
contract: manual storage, authentication, live editing, or deployment integrations.

1. Write the user-facing page in `docs/site/priv/views/docs/`.
   Use Markdown for guide prose. Insert a code example on its own line as
   `@snippet NAME "file/path"`; append `terminal` for a terminal-style block.
   The docs renderer reads `NAME` from `priv/docs/snippets/`, escapes the code,
   and displays the file label. Keep Mustache for pages that need dynamic content.
   Preserve explicit heading anchors with `## Heading {#existing-id}`. Tutorials use
   generated apps. Include steps, expected results, plain-English explanations,
   expandable Erlang vocabulary, and diagrams when they clarify the workflow.
2. Put executable code in `docs/site/priv/docs/snippets/*.txt`. Display it with
   `@snippet NAME "file/path"` in Markdown or an escaped
   `{{data.snippets.NAME}}` binding inside `<pre><code>` in Mustache. Tutorial
   files are tested by copying or executing that same file; do not transcribe a
   second fixture. Concept snippets need no test. Where one is cheap and
   useful, prefer an in-process docs EUnit test over installing another
   generated app: the docs catalog tests can compile and call a small module,
   and their excerpt pairs check that each blank-line-separated block of an
   excerpt appears verbatim in its tutorial source.
   Application modules that build HTML include
   `zev_html/include/zev_html.hrl` and use its element macros such as
   `?Main([?H1(Title), ?P(Body)])`. Use ordinary Erlang lists for siblings
   in helpers, branches and comprehensions. Call `zev_html:element` and `zev_html:void`
   directly only in Erlang shell transcripts, where the header cannot apply,
   or when the tag name is computed at runtime. Do not introduce local
   aliases for the constructors.
3. Add a catalog entry in `docs/site/src/zev_docs_catalog.erl`: unique slug, title,
   group, description, and table of contents matching actual heading IDs. The
   catalog owns routes, navigation, and previous/next links. A new group also
   needs inclusion in `navigation/2`.
4. Link from the prerequisite and next-step pages and the root README. Keep
   workflow links on the site. Links to optional source examples, standards,
   contributor contracts, and dated evidence are permitted when clearly labeled.
5. Classify any new repository document in the [documentation map](../README.md#repository-document-map).
   Keep app-building guides on the site only; do not leave Markdown pointer
   copies. Preserve useful historical material under an explicitly identified
   contributor or design destination.
6. Write for the current published version. Keep older compatibility details in
   release history and label source-only work explicitly. The Fieldnotes
   tutorial uses an installed CLI and its generated
   release-tag dependencies; optional setup must preserve that selection. Its
   integration check packages a separate CLI from the local producer fixture,
   executes the displayed bootstrap through PATH, and checks that direct
   dependencies name the current release tag and every locked framework
   revision matches that producer. The fixture substitutes the matching local
   tag for unpublished release validation; do not test new code against an older
   published tag. Update the bootstrap and consumer check together when their
   contract changes. Do not imply that updating
   the installed CLI changes an existing app's dependencies or database schema. Preserve existing
   module-layout examples when they teach computed HTML or compatibility; new
   generated apps select `~"layouts/site"` without a pass-through module.

Current guide installation pins are checked and updated by
`escript scripts/release_metadata`. Historical site pages belong in
`priv/views/docs/history/`; their displayed code files use the `history_` prefix
in the snippets folder. Both are excluded from coordinated pin updates. The
historical site pages own their content; `docs/releases/*.md` are pointers.

Repository API implementations and exported types define behavior. Practical
application guides and configuration/command reference live on the site.
Module, function, type, and callback reference prose belongs in native source
documentation attributes. Contributor design notes may
record rationale and older decisions; identify dates and subsequent changes
rather than silently rewriting evidence. Link to the current public reference
when a design document is no longer an instruction for users.

## Maintain native API documentation

Ze'ev requires OTP 28, which compiles `-moduledoc` and `-doc` Markdown into each
module's BEAM documentation chunk. These attributes require no extra library.
Public framework modules carry native documentation.
This includes behaviour contracts and adapter entry points, not just the
application-facing facade functions.

The `zev` command is the public CLI interface; `zev_cli`'s Erlang exports serve
the packaged launcher and remain internal. `zev_html_transform` documents its
compiler diagnostics. Resource snapshots
are internal; applications refresh them through `zev:reload_resources/1` and
verify their results through request handlers or HTTP.

- Put a short `-moduledoc` overview after `-module`. Describe the module's role,
  how its functions work together, and its public boundary.
- Put `-doc` before a public function, type, or behaviour callback. Describe
  inputs, options/defaults, results, meaningful errors, and lifecycle guarantees
  that a caller needs. Retain `-spec` declarations for types. Use triple-quoted
  strings for multiline Markdown and short examples that can be checked against
  the implementation.
- Assume agents retrieve individual entries. Lead with the operation and use
  exact names, defaults, return shapes, and errors. Omit filler and facts already
  clear in the spec. Link shared contracts by module/function/arity; retain
  preconditions and safety/lifecycle constraints needed for that entry. Shorten
  prose without changing meaning or making readers load unrelated material.
- Review exported helpers individually. Use `-doc false.` for intentionally
  internal exported functions and `-moduledoc false.` for internal modules.
  These hide documentation entries; they do not change Erlang visibility or
  access control. Ordinary private functions keep ordinary comments.
- Keep `-compile(warn_missing_doc).` on framework modules.
  OTP 28 then checks missing module, function, type, and callback documentation;
  the existing warnings-as-errors setting makes omissions fail compilation.
- Keep complete application walkthroughs on the site. Link to them when useful;
  any future generated API reference should consume these attributes. Only add
  `since` metadata when the actual introduction version has been verified.

From the framework root, with OTP 28 on PATH, compile and open a shell with the
compiled libraries available:

```sh
rebar3 compile
erl -pa _build/default/lib/*/ebin
```

In that shell, `h(zev_http, form, 1).` displays function help and
`h(zev_html).` displays the module overview. `ht(zev_store, query, 0).`
shows type help, and `hcb(zev_page, render, 1).` shows a behaviour callback's
contract. `code:get_doc(zev_live).` returns the structured module and callback
documentation. Exit with `q().`.

Verify the actual text in the compiled docs, then repeat retrieval from a
standalone consuming app on OTP 28 so package boundaries are covered. Execute
new examples and run relevant existing tests. Compilation with `no_docs` or
stripping documentation chunks can remove this help; older releases may also
lack it. Inspect the matching dependency source in that case. A `hidden` entry
identifies an intentional implementation boundary, not missing documentation.

## Maintain installed agent skills

`apps/zev_cli/priv/skills/zev-app/` owns the shared Codex/Claude Code guidance.
Keep `SKILL.md` focused on version checks, task selection, and shared constraints.
Put conditional detail in linked references; agents should read only those their
task needs. Use installed native API entries for contracts and matching-revision
guides for complete workflows. Avoid copied manuals and generic coding advice.

Retain exact names, paths, commands, return shapes, and essential security/lifecycle
rules. Shorter wording must preserve useful decisions. Keep examples canonical:
the packaged-skills check executes the page recipe's actual fences; other recipes
link to the site's tutorial snippets. Do not maintain a second application example.

For substantial changes, record before/after word counts and exercise representative
tasks in isolated consuming apps. Record which references/API entries were read,
the resulting changes, checks, and limits. Report token or cost savings only when
actually measured. Test discovery and successful use, not exact prose or headings.

## Verify the change

Run these checks from the framework root, using a local `REBAR_CACHE_DIR` when
needed:

```sh
rebar3 eunit --application zev_docs
escript scripts/check_docs
escript scripts/release_metadata --test
escript scripts/test_docs_cli --unit
escript scripts/test_docs_cli
escript scripts/test_user_guides
escript scripts/test_markdown
escript scripts/test_content
escript docs/site/bin/static test
```

The first two check catalog navigation, headings, internal links, literal code,
snippet references, document classification, and compatibility pointer targets.
The documentation checker builds the private `tools/` Rebar project, including
the pinned HTMerl HTML parser, without building or starting the framework. It
requires OTP 28+ and `rebar3` on PATH; the first run fetches its dependency. A
successful run prints the checked page and document counts. Run
`escript scripts/check_docs --test` to exercise its failure cases, or
`escript scripts/check_docs --root /path/to/checkout` to check another checkout.
The release check ensures historical pins survive a future version update.
The docs CLI checks build a separate private project in `tools/integration/`.
Its process helper uses pinned `erlexec`, which needs `make`, `patch`, and a C++17
compiler. On macOS, install Xcode Command Line Tools with
`xcode-select --install`. Framework consumers and the pure metadata/docs
project gain no dependencies from this integration project.

The repository keeps only the small Hello verification app. For independent
package and generated-app checks, use `escript scripts/test_distribution --integration`
below. It builds a disposable consumer and checks its dependency closure and
unchanged lockfile after a fresh clone. The user-guide checks build disposable
apps from the code displayed on the site.

Run `escript scripts/test_auth` from the framework root for the real sign-in
guide. It installs the displayed canonical snippets into an ordinary generated
`tasknotes` app, creates local accounts, and checks login, logout, session
rotation, private todo ownership, memory-session expiry, and opt-in durable
sessions in development and source-hidden relocated releases. Account and
session-table setup run before serving. It uses disposable databases and the shared integration tooling and
Common Test logs. Its browser assertions need Deno and Playwright Chromium and
WebKit; see [Browser test tools](#browser-test-tools). The private integration
tooling needs `make`, `patch`, and a C++17 compiler; account verification uses OTP's
`crypto` application. A successful run reports one passed Common Test scenario;
`--unit` runs shared helper tests.

These checks exercise packaged launchers, command arguments and exit
codes, generated files, route inventory, all three server modes, and real
`q().` shutdown. `--unit` checks process/HTTP/file helpers, including timeout,
owner failure, process-group cleanup, separate cookie jars, redirects, error
responses, and compressed bytes. Common Test writes detailed scenario logs
under `tools/integration/_build/test/logs/`; a successful run reports one passed
scenario.
Use `escript scripts/test_docs_cli --command /path/to/zev` to check an installed
command for real inventory and server behavior. Command capture still uses the
packaged launcher because installation wrappers may set PATH themselves.
The generated-app check executes displayed modules with disposable databases
and sessions, tests writes and competing edits, and verifies restart persistence.
It uses a temporary local dependency repository containing the current source;
it does not publish or test a future feature against an older released tag.

Run `escript scripts/test_static_export` for application export. It generates a
journal, installs the optional exporter, executes the guide's displayed call,
and checks root and project-prefix builds, collection renaming, omitted drafts,
configured assets and failed-build preservation. Chromium and WebKit visit the
relocated output through a Deno static file server with the generated app and
dependency checkout moved away. It requires the same Deno/Playwright tools;
screenshots go to `_build/static-export-review/`. This scenario also runs in
`escript scripts/test_distribution --integration`.

The docs export check builds GitHub Pages-compatible files at the root and under
`/zev/`, serves only the generated files through Ze'ev's asset, router, and HTTP libraries,
and runs the desktop/mobile browser checks. It also checks nested direct visits,
refreshes, missing pages/assets/anchors, preservation of literal code, and failed
rebuilds. It needs Deno and Playwright Chromium; install the pinned tools as described in
[Browser test tools](#browser-test-tools). Set `CHROMIUM_EXECUTABLE` to use a local
browser. Screenshots go to
`_build/docs-export-review/`; inspect them. This verifies the artifact locally;
it does not deploy to a GitHub account. Follow the
[Pages walkthrough](../site/README.md#publish-the-files-to-github-pages) to publish.

The coverage audit retained existing pages for configuration, views, development,
query strings, and diagnostics. Gaps were added as expandable explanations:
embedded application ownership and configuration inspection, page-contract and
response metadata rules, independent view loading and safe content, and structured
logging fields and transport boundaries. Query parsing and reload behavior already
had substantial site coverage and remain in their existing guides.

Use `escript scripts/test_assets` for asset cache/compression behavior, browser CSS/JS
refresh, and a relocated generated release (requires Deno and Playwright).
The optional asset-manifest library is covered by its package tests and
`escript scripts/test_asset_manifest`, which builds and serves a disposable
generated app and checks its packaged release. The [manifest guide](http://localhost:8080/docs/asset-manifests)
explains its format, asset lookup, and deployment responsibilities; the repository
does not maintain a browser-asset compiler or publication recipe.
Use `escript scripts/test_tailwind` for Tailwind setup, class discovery, coordinated
reload failures/recovery, Git-ignore boundaries, and a clean relocated release.
It uses the canonical displayed nested-card snippets and runs its Chromium and
WebKit assertions with Deno; see [Browser test tools](#browser-test-tools).
`escript scripts/test_asset_processing` executes the optional CSS recipe with its
pinned Deno/esbuild tools, browser recovery, frozen-lock checks, and release
failures (needs Deno, Playwright, and registry access on the first build).
These checks use Erlang for scaffolding, process ownership, file edits,
wire bytes, compiler output and release checks; they need no Python. Each reports
one passed Common Test scenario in the shared integration log directory.
The user-guide, Markdown, and content checks use canonical snippets in separate
generated apps, with real shell setup, browser forms and live reload, and
relocated releases whose source directories are hidden. They require Playwright
and Deno for browser assertions, but no Python or separate Node.js installation.
Each reports one
passed Common Test scenario in the shared integration log directory; `--unit`
runs the private helper tests.
Use `scripts/test_docs.sh` for the complete beginner-example gate. It runs
`escript scripts/test_user_guides` once, then checks the README's independent
minimal app. The distribution integration check invokes this same gate, so the
cumulative journey is not omitted there. It executes displayed shell commands
and prepares their canonical files with Erlang functions in the private `tools/`
projects; this check needs no Python. Run
`escript scripts/prepare_docs_tutorial --test` for failures such as changed edit
anchors, an extra README code block, and malformed SVG. Use
`escript scripts/test_database_schema` for schema recovery. It compiles the
displayed models and seed code, checks rollback and an additive SQLite upgrade,
and verifies records after recovery and refusal of an unsafe change.

Run `escript scripts/test_user_guides` to build Folio from the displayed minimal project commands.
It runs the note test before replacing the files for the notebook, checks the
package pins at both steps and exercises navigation with JavaScript disabled
in `tools/browser/folio_test.ts`. Chapter 3 uses `tools/browser/folio_write_test.ts`
for two-tab edits, validation and confirmation without scripts. Chapter 4 repeats
the form checks on SQLite, saves a note, stops the server and opens the saved
path on a new server. Chapter 5 checks the pinned parser and exercises the
editor and preview at the split threshold in `tools/browser/folio_preview_test.ts`.
Chapter 6 upgrades the same notebook, verifies the old bookmark is still listed,
and checks pagination and history in `tools/browser/folio_search_test.ts`.
The chapter 6 follow-up adds `tools/browser/folio_autosave_test.ts` to check
a delayed create, another writer, text composition, validation and a lost
request in Chromium and WebKit. To check form restoration in Firefox too,
install the matching Playwright Firefox build. With Folio running against
a disposable database, run the following from `tools/browser/`.

```sh
ZEV_TEST_BASE=http://127.0.0.1:4000 ZEV_TEST_BROWSERS=firefox deno test --frozen -A folio_autosave_test.ts
```

Chapter 7 runs both writer commands in a terminal against the same migrated
database. It checks that neither password is echoed. The browser test in
`tools/browser/folio_private_test.ts` opens the old bookmark as its owner,
checks a separate writer without scripts, and tries autosave from an old tab
after switching accounts. Run it only against the disposable test notebook.

Chapter 8 adds Live to the generated app, repeats the session tests and uses
`tools/browser/folio_live_test.ts` for delayed updates, composition, fallback,
reconnection and the boundary between preview and autosave.

Chapter 9 upgrades that database, repeats the private and Live tests and runs
`tools/browser/folio_share_test.ts`. It uses separate browser profiles to check
invitations, scoped links, role changes, an open draft, revocation and presence
across tabs. The test expects the disposable owner and lee accounts from
the chapter 7 exercise and removes its shared note and membership.

Chapter 10 runs the earlier access and preview checks again. In
`tools/browser/folio_together_test.ts`, two browser profiles edit a new shared
note. Check convergence, selection, a delayed read, repeated notifications,
composition, overlapping edits, a stale resolution, reconnect and revocation.
The Live test counts saves separately from read-only revision checks.

Chapter 11 adds two tables to the same notebook. The transfer exercise in
`tools/browser/folio_files_test.ts` uses a disposable binary fixture a little
over 3 MiB. It holds a part during autosave, cancels it, drops a successful
finalization reply, compares downloaded bytes, revokes an editor during
finalization and removes the file and note. Run with the default 8 MiB limit.

Chapter 12 adds the history table and reruns access, collaboration and files.
`tools/browser/folio_recovery_test.ts` drops a committed create response,
reopens an offline draft against changed text, races a restore with a second
tab and checks sign-out cleanup. Use a disposable browser profile.

Chapter 13 adds the released PostgreSQL adapter. The cumulative journey builds
the displayed files on SQLite. Repeat the PostgreSQL exercise when changing
the importer or upgrading the adapter. For this TLS exercise, use a disposable
owner with the journey password. Run `deno test --frozen -A folio_database_test.ts`
in `tools/browser` with `ZEV_TEST_BASE` set to the loopback URL. Set
`FOLIO_CHECKPOINT=prepare` on SQLite, `verify` after import and `restored` on
the isolated restore only. Verify the original again, then check certificate
rejection, a refused second import, a late rollback, an outage and the read probe.

Chapter 14 builds the displayed OTP release, including the startup and
database readiness tests. The distribution check runs this same journey.
Keep the paid Render exercise separate. For deployment changes, deploy an
empty disk behind HTTPS and verify two writers, an upgrade and a restart
with sample data. Check an absent mount fails and the health check sets
no session cookie. Never use the journey passwords on a hosted service.

Compare the displayed files with the matching
chapter tag in the app repository when editing a chapter. Verification uses
the local package fixture and needs no access to that repository.

Run `escript scripts/test_user_guides` for the cumulative Fieldnotes chapters:
greeting, shared layout/components, live interaction, invalid forms, a second
generated resource, session/API writes, styles and page scripts, and a relocated
release with its own database. The driver is
`tools/integration/src/zev_learning_journey.erl`; browser assertions live in
`tools/browser/learning_journey_test.ts`. The records checkpoint also runs
`tools/browser/fieldnotes_shell_test.ts` before and after the displayed shell
queries. Keep both reads in the same server session so the earlier map
survives the browser edit. The journey preserves the former tutorial's
routing, path-helper, worker, asset and component assertions. Separate consumers
retain configuration/error-page behavior and the manual record adapter's
relationships, missing values, failures, search, pagination, conflicting writes
and restart persistence. Keep that coverage when moving a snippet or retiring a
fixture; do not substitute a different example for a displayed file.
`escript scripts/test_database_maintenance` checks generated-app
and packaged-release offline commands. It checks setup, repeatable seed, status,
backup, fresh restore, file selection and rejection of existing destinations
or damaged backups.
These checks use the same private integration tooling and log directory as the
CLI scenarios; each reports one passed Common Test scenario. Their files and
databases are temporary, and they need no Python or Node.js. Add `--unit` to run
the shared helper tests.

Run `escript scripts/test_durable_sessions` for the standalone session guide,
cookie and CSRF behavior on both loopback hostnames, saved names and revocation
after shutdowns and crashes, and offline expiry, renewal, and conflict checks.
It also executes the local `escript scripts/durable_sessions` walkthrough,
including interactive `q().` shutdown and refusal to overwrite an existing demo.
The default check needs no Python or Node.js. Add `--published` to install published
packages or `--browsers chromium,webkit` for Playwright form checks, optionally
with `--screenshots DIRECTORY`. The Erlang driver owns application VMs and their
crash/restart lifecycle; browser assertions use Deno with the pinned Playwright
tools. It uses the
same private integration tooling and Common Test log directory as the CLI checks.

For the optional session, CSRF, and database libraries, including database
release setup and control, run from the framework root:

```sh
escript scripts/test_optional_install
```

This installs the displayed dependency snippets into a fresh generated
application, checks its exact dependencies and shared version, and runs the
database guide's model, pool and middleware. It checks that offline status
leaves a missing file absent, that requests return 503 before setup and that
tests and restarts preserve saved rows. It then builds a real OTP release and controls it
with the packaged launcher's `rpc`, `eval`, and `stop` commands in foreground
and console modes. Before each write or stop it checks that the node name and OS
process ID belong to the release it started; an unrelated release node must
keep running. The check uses the same local package registry, native
tooling requirements, and Common Test log directory as the distribution check
below; success reports one passed scenario. Use `--published` to install
the published packages, `--command /path/to/zev` to generate with an installed CLI, or
`--unit` for the helper tests. It needs no Python or Node.js.

Run `escript scripts/test_generators` from the framework root to exercise all
generators through a separately packaged CLI and the generated project's CLI.
It checks previews, collisions, generated tests and model contracts, then follows
the emitted setup guide and submits typed resource forms, including invalid
values and competing saves. It changes the generated resource’s collection
address in its application-owned path helper and checks that declarations, links,
form actions, and redirects follow the change. It also executes the canonical
page-behavior guide and verifies its native JavaScript import, button, escaped server values, and
page-specific styles in Chromium and WebKit; install the [Deno browser tools](#browser-test-tools).
The routing guide’s exact helper and test snippets run in `scripts/test_docs.sh`.
Router path helpers are covered by `zev_router` tests and its standalone package
check in `test_distribution`. Run `escript scripts/test_generators --unit` for
its shared helper tests.

For package, scaffolding, or dependency changes, run from the framework root:

```sh
escript scripts/test_distribution --integration
```

This builds and tests every library in a separate consumer, checks exact
application dependencies and shared versions, then exercises a generated
application, a fresh clone with an unchanged lockfile, and a coordinated upgrade.
It copies the checkout to a temporary folder, builds its packages and serves
them from a local registry signed with a throwaway key. Only the registry
address and key in that copy's app template differ from a real installation.
Each run has its own package cache. Nothing is published.
The command uses the same native tooling requirements and Common Test log
directory as the CLI checks above; success reports one passed scenario.
Use `--packages zev_http,zev_cli` for selected library checks, or `--published`
to install the current release and skip the simulated upgrade. It first compares
every published package with this checkout.
The default and selected-package checks require no Python or Node.js.
`--integration` also runs the CLI/docs shell checks and Erlang reload/Tailwind
checks. No distribution mode needs Python; browser assertions still require
Playwright and Deno.

Run `escript scripts/test_skills` to check the optional assistant guidance through
a separately packaged CLI and a generated app. It executes the canonical skills
command snippet, verifies target selection, previews, updates and removal, and
checks preservation of edited and custom files. It compares all packaged and
installed references, resolves their links, executes the page/rendering examples,
and checks targeted native API help plus matching-source fallback in a standalone
consumer. It is included in `escript scripts/test_distribution --integration`.

Run `escript scripts/test_reload` for generated-app CLI reloads, resource and
code failure isolation/recovery, header and route changes, build-setting guards,
and both opt-out modes. Its default check needs no browser runtime. Set
`ZEV_TEST_BROWSERS=chromium` or `ZEV_TEST_BROWSERS=webkit` to enable strict-CSP
browser checks, dirty forms, POST protection, runtime restart and the polling
fallback. This check accepts exactly one engine: a journey ends in polling mode,
so the next engine needs a fresh app. Use `test_sse` to run a separate journey
for each engine. `escript scripts/test_sse` runs the stream lifecycle tests
(with Deno) and that reload journey in
Chromium and WebKit. Erlang owns all test application and browser processes.
Both commands report one passed Common Test scenario; `--unit` runs shared
helper tests.

For visual and browser checks, start the site and run
`deno test --config tools/browser/deno.json --frozen -A tools/browser/docs_test.ts`
from the framework root. Set `CHROMIUM_EXECUTABLE` to use a local browser and
`ZEV_TEST_BASE` if the printed address differs from `http://127.0.0.1:8080`.
Inspect its screenshots as well as
the automated overflow checks. Test desktop and mobile navigation, open
explanations, tables, diagrams, and scrollable code blocks. The HTTPS security
suite uses the disposable fixture described below; its proxy runs locally under
Deno, not on a public Caddy deployment.

The manual security suites start their own Erlang fixture from the test-profile
build. From the framework root, compile it and run the HTTP and HTTPS journeys:

```sh
rebar3 eunit
cd tools/browser
deno task sessions
deno task https
```

The commands after `cd tools/browser` run in that directory.
The HTTP suite defaults to Chromium; HTTPS defaults to Chromium and WebKit.
Use `ZEV_TEST_BROWSERS=chromium,webkit` to run both HTTP journeys too. The HTTPS
suite also needs OpenSSL to generate a disposable one-day certificate. It keeps
`node:http`, `node:https`, and `node:net` through Deno's compatibility layer to
preserve exact Host headers, CONNECT tunnelling, and certificate verification.
Both suites share an Erlang process helper that waits for readiness, captures
server diagnostics, and stops the fixture on success or failure. They need no
Node.js installation. The [asset-fingerprint investigation](../design/asset-manifest.md#evidence-and-implementation-gates)
is another manual Deno check; it starts two local HTTP origins.

Run `escript scripts/test_live` on OTP 28 to verify the live component
walkthrough. It runs the shipped client in Chromium and WebKit, builds a minimal
standalone consumer, and adds the example greeting to an ordinary Hello page.
It checks the independent component and the `live_members` walkthrough in
local applications and in source-hidden relocated releases. The private test driver uses disposable files, not application HTTP
routes. It checks drafts, validation, competing saves, process recovery, access
loss, cleanup, CSP, and the absence of automatic save replay. Separate browser
checks cover first-party DOM reconciliation, independent components, Unicode
patches, repeated fields, and bounded multipart uploads. Registry EUnit tests
start two temporary BEAM peers to check owner routing and admission. Browser and native
build prerequisites are the same as the guide checks below.

The same command also runs an isolated private-todo fixture through a disposable
local HTTPS edge in Chromium and WebKit. This fixture verifies passwords and
record grants, rather than using the guide's freely selectable demo profiles.
It exercises anonymous/cross-record attempts, guessed connections, role/grant
revocation, logout, renewal, idle expiry despite heartbeats, store outage, and
recovery without replaying writes. Both protected regions must clear while an
unrelated draft survives. The fixture prints observed revocation times; these
measure responsive local delivery, not a hosted deployment or recall of sent
frames. Only its browser contexts ignore its one-day test certificate. OpenSSL
and permission to open local sockets are required; no host trust-store changes
or real account credentials are used. The canonical app and relocated release
also check the included client asset's HEAD, ETag and gzip responses.

## Supabase HTTP transport investigation

The opt-in httpc evaluation runs
`escript scripts/test_supabase_httpc --output REPORT.json` from the repository
root with OTP 28.4.1 or newer. It compiles isolated current/prototype consumers
and uses synthetic loopback TLS fixtures, without Rebar, external packages,
hosted credentials or changes to the production transport. The report distinguishes
asserted API checks from observations of native size-limit behavior. It is not
part of the default correctness suite or a timing gate.

## Browser test tools

Browser assertions and the optional CSS recipe use [Deno](https://deno.com), a JavaScript runtime that uses web-standard APIs and
records exact tool versions in a lockfile. Our own test code prefers Deno and
web APIs. Playwright itself still uses Node APIs, which Deno provides through
its compatibility layer, so no Node.js installation is needed. The Deno tests
live in `tools/browser/`, next to the Erlang harness in `tools/integration/`
that starts them. Assets, Tailwind, Markdown, content, user guides, durable
sessions, reload, docs, and stream lifecycle checks use Deno.
The manual sessions/HTTPS suites and asset-fingerprint investigation also use
Deno. The opt-in SSE proxy and capacity check
uses `escript scripts/test_sse_proxy --caddy PATH --output REPORT.json` with a
separately verified native Caddy 2.11.7 binary. It is a local manual measurement,
outside the default tests, and does not contact a hosted service.
The CSS recipe check also uses the pinned Deno/esbuild setup. No maintained
browser or recipe check requires a separate Node.js or npm installation.

Install Deno 2.9 or newer, for example with `brew install deno`, and check that
`deno --version` prints `deno 2.9` or later. Then, from the framework root, move
into the Deno project; the commands in this section run there:

```sh
cd tools/browser
deno install --frozen
deno task browsers
```

`deno install --frozen` downloads Playwright 1.63.0 and Deno's standard
assertions at the versions and checksums recorded in `deno.lock`. If
`deno.json` and the lockfile disagree, it fails instead of rewriting the
lockfile. `deno task browsers` downloads the Chromium and WebKit builds for that
Playwright version into Playwright's shared cache (`~/Library/Caches/ms-playwright`
on macOS); set `PLAYWRIGHT_BROWSERS_PATH` to use another directory. Run both
again only after `deno.json` changes. To change a pinned version, edit its
entry in `deno.json`, run `deno install` without `--frozen` to update
`deno.lock`, and commit both files.

Still in `tools/browser`, confirm the setup with the tests that need no browser
or running app:

```sh
deno task unit
deno task check
```

`deno task unit` checks the stream lifecycle, Live client and browser harness.
Expect two summaries, `ok | 4 passed | 0 failed` and `ok | 5 passed | 0 failed`.
`deno task check` type-checks, lints, and checks the formatting of every file;
run `deno fmt` to fix formatting. Run both locally when changing browser tooling.

The browser tests need a running app, so run them through their checks. Return
to the framework root first:

```sh
cd ../..
escript scripts/test_tailwind
```

The Erlang harness runs each test file with
`deno test --config tools/browser/deno.json --frozen` plus the permissions that
file needs. The stream lifecycle tests only read the two browser scripts they
check, so they get `--allow-read`. Browser tests get `-A`, which allows every
permission: a test that starts browser processes can already do anything, so
narrower flags would not make it safer. Inputs arrive as environment variables,
such as `ZEV_TEST_BASE` for the address of the app under test. Markdown and
content also receive `ZEV_TEST_APP`; the cumulative tutorial receives `ZEV_TEST_BASE`
and the independent record checks receive `ZEV_TEST_RECORDS`; durable sessions
receive `ZEV_TEST_BASE`, `ZEV_BROWSER_RESTART`, and `ZEV_TEST_BROWSERS`, with optional
`DURABLE_SCREENSHOTS` for captures. These
replace positional command-line arguments. Set
`ZEV_TEST_BROWSERS=chromium` to run one engine, or `CHROMIUM_EXECUTABLE` to use
a local Chromium build. The harness also sets `ZEV_TEST_LIFELINE=1`, which makes
a test exit when the harness closes its standard input, so Playwright closes its
browsers even if the test process is never stopped directly.

### Test concurrent Live sessions

Use the internal [Live client](../../tools/browser/live.ts) when a test needs
to observe several independent sessions. It reads the HTML sent to a named
region, including incremental edits. Use Playwright for the rendered DOM,
focus, clicks and reconnect behavior.

From the repository root, run `ZEV_TAILWIND_SKIP=1 rebar3 compile`. From
`tools/browser/`, run the following with port 4484 free. The example starts
[Commons](../../experiments/commons/README.md) with a temporary database.
One tab moves a boat. The other waits for the boat to appear in a new square.

```sh
deno eval --frozen '
import { cohort, connect } from "./live.ts";
import { isolated, origin, start } from "../../experiments/commons/lab.ts";

await isolated(async (dir) => {
  const server = await start(dir);
  try {
    await cohort(2, () => connect(origin + "/world"), async ([pilot, viewer]) => {
      await viewer.until((html) => html.includes(`data-nearby="1"`));
      viewer.reset();
      await pilot.send("move", { dir: "east" });
      await viewer.until((html) => html.includes(`class="peer"`));
      console.log(viewer.counters());
    });
  } finally {
    await server.stop();
  }
});'
```

Expect positive `frames` and `bytes`. The counters cover JSON data lines
received since the reset. They exclude HTTP headers and browser rendering.

- `connect(url)` creates a fresh session for the `main` region. Pass
  `{ region: "summary" }` to watch another region. For sign-in, pass a
  `setup` callback that returns the form submission response. The probe
  keeps one session cookie and reloads the page before connecting. See the
  [board setup](../../experiments/commons/live.ts).
- `cohort` opens up to 16 clients at a time, waits for them all to mount
  and closes them even if a client or assertion fails. When using
  `connect` directly, call `close()` in a `finally` block.
- Await each `send` on a given connection. It waits for the HTTP response
  and acknowledgement. Use `Promise.all` across connections and `until`
  to check other readers separately. Each wait has a 15-second deadline.
  A remount fails the observation. For explicit connection replacement,
  see [the reconnect workload](../../experiments/concurrency/http_bench.ts).

## libSQL record verification

To check libSQL on Apple silicon, start Apple Container and run
`scripts/test_libsql` from the framework root with OTP 28 and rebar3.
It starts a pinned, authenticated sqld server on loopback, runs the store,
pool, scope, inspection and drift tests in separate namespaces and checks
the [member example](../site/priv/views/docs/adapters.md).
The script deletes the disposable server when it exits. No hosted account
or external database credentials are needed.

## SurrealDB document verification

From the framework checkout with OTP 28 and the SurrealDB 4 server binary,
follow [the local document example](../site/priv/views/docs/adapters.md).
Leave the temporary in-memory server running after exiting the Erlang shell.
From the framework root run:

```sh
ZEV_TEST_SURREALDB_PORT=18993 rebar3 eunit --application zev_surrealdb
```

Expect five passing tests. The opt-in test uses the example database user
on `127.0.0.1` and a random draft ID. It checks duplicate creation, competing
writers, stale revisions, delete and recreation. Stop the server with Ctrl+C.
Without that environment variable the four local tests use only OTP and
temporary loopback fixtures.

## Supabase guide verification

The public guide follows one generated-app journey. Manual integration belongs
in `/docs/supabase-existing`; keep source CLI packaging and commit-pin maintenance
in [the contributor preview procedure](supabase-preview.md). The shared
`views/supabase/availability.mustache` partial is updated with the recipe during
release preparation. Keep released onboarding free of preview-only instructions.

From the framework root on OTP 28+, run:

```sh
escript scripts/test_supabase --fixture /absolute/path/to/private-fixture.json
```

Use a designated disposable Supabase project with the canonical schema from
`docs/site/priv/docs/snippets/supabase_schema.txt` already applied, and two
confirmed email/password accounts reserved exclusively for this check. It needs
rebar3, Deno, the pinned Chromium/WebKit tools from
[Browser test tools](#browser-test-tools), and the integration tooling's native
build prerequisites. Save the fixture outside the repository, restrict its file
permissions, and replace every placeholder in this JSON shape:

```json
{
  "url": "https://YOUR_TEST_PROJECT.supabase.co",
  "publishable_key": "sb_publishable_REPLACE_WITH_TEST_KEY",
  "secret_key": "sb_secret_REPLACE_WITH_SERVER_TEST_KEY",
  "users": {
    "alice": {
      "email": "ALICE_TEST_EMAIL",
      "password": "ALICE_TEST_PASSWORD",
      "id": "ALICE_CONFIRMED_USER_UUID"
    },
    "bob": {
      "email": "BOB_TEST_EMAIL",
      "password": "BOB_TEST_PASSWORD",
      "id": "BOB_CONFIRMED_USER_UUID"
    }
  }
}
```

For the hosted Supabase Auth journey only, omit `secret_key` and run:

```sh
escript scripts/test_supabase --fixture /absolute/path/to/private-fixture.json --mode supabase
```

Cleanup then signs in as each reserved test user and deletes
only rows allowed by that user's RLS policy. The full two-mode check still needs
the server secret for application-owned local accounts and their cleanup.

For registration, recovery and durable sign-in without a hosted project, run:

```sh
escript scripts/test_supabase_accounts
```

This opt-in check requires OTP 28, rebar3, Deno, Chromium and WebKit, `openssl`,
and a running Apple container system. It starts disposable PostgreSQL 17.9,
GoTrue 2.196.0 and PostgREST 14.17 services, captures all SMTP locally, and removes
its containers and temporary state afterward. Downloaded images remain cached.
It uses synthetic credentials and a generated CA; the application still verifies
provider TLS certificates. Browser contexts permit that test-only certificate
when following email links. No hosted credentials, external email delivery or
system trust-store changes are involved.

The check generates both app modes and exercises email confirmation, password
recovery, real token refresh, private records, same-cookie restarts, logout replay
and source-free relocated releases. Use `--browsers chromium` for a focused run;
the default verifies both Chromium and WebKit. It is an explicit integration
check for auth, session, setup, generator or deployment changes, not a prerequisite
for unrelated text or styling edits. Hosted delivery/settings still need a
separately authorized project; this fixture does not certify every hosted or
self-hosted Supabase configuration.

Run `escript scripts/test_supabase_setup` from the framework root on OTP 28+
for provider-free fresh-app recipe verification. It packages the CLI separately,
executes the displayed quick start, and checks both modes without provider
credentials. It also exercises `.env` readiness plans, the explicit offline
session installer, repeat key preservation and failure when selected stores
have not been installed. Use `--unit` for shared helper tests. Hosted database behavior is
covered by the fixture check above.

The fresh-app quick start displays
`docs/site/priv/docs/snippets/supabase_quick_start.txt`. Its CLI recipe assets live
in `apps/zev_cli/priv/supabase/`; keep application code and SQL aligned with the
manual guide's canonical snippets. The generated `docs/supabase.md` must explain
both explicit account modes, operator SQL/account setup, configuration and clean
release credential setup. Recipe checks must use a separately packaged CLI,
verify placeholder-only configuration and no generated `.env`, and exercise a
standalone app whose framework packages share the reviewed runtime pin. Include
preview/no-write and unsupported-option checks; preserve ordinary `zev new`
behavior. Hosted-provider verification still requires the disposable fixture
above; do not turn provider setup into application startup.

The hosted check creates each app through `zev new tasknotes --supabase`
(with `--local-auth` for local accounts), then exercises both modes: separate browser
identities, private CRUD, validation, competing revisions, logout and relocated
packaged releases. Supabase Auth mode installs the documented durable browser and
encrypted-token stores. The check moves the in-memory expiry into the refresh
window without exposing a token, proves that a real hosted refresh rotates every
credential, restarts with the same browser cookie, abruptly stops after logout,
and confirms the old cookie and CSRF token remain revoked. It repeats that durable
journey in a source-free relocated release with a fresh release store. Development
reads the explicit `.env` file; the release receives host environment overrides
with no packaged `.env`. Local-account mode uses a temporary SQLite credential
database and retains its independent memory-session journey; dedicated
checks own durable local-account acceptance. Both modes save todos through HTTP.
SQL setup remains an operator step, never normal startup.

The default two-mode run requires the server secret for local-account cleanup.
It deletes **all todos belonging to the two fixture user UUIDs and the
corresponding derived local-account owners**. The focused Supabase Auth run uses
each test user's bearer token instead and can delete only that user's rows under
RLS. Use fresh reserved test users, never real application accounts; their
existing records would be deleted. Both paths keep the SQL schema and unrelated
owners' records. A hard interruption or provider outage may leave fixture-owned
rows behind; inspect and remove only those rows. Never commit the fixture, keys
or passwords, and use placeholders in screenshots and shared evidence. Success
prints a passed scenario for each mode followed by fixture-record cleanup
messages.

## Local Linux verification

### PostgreSQL adapter

From the framework root, run `scripts/test_store` with OTP 28, rebar3 and
PostgreSQL's `initdb` and `pg_ctl` on your path. It creates a private cluster
on a Unix socket, runs the shared store tests and restarts PostgreSQL.
Expect one surviving loan and a retried receipt with identical contents.

To check the complete generated-app private-todo walkthrough, run
`escript scripts/test_postgres_auth` from the framework root. It uses the same
disposable TLS fixture and prerequisites below, plus Deno and the pinned
Chromium/WebKit tools from [browser test tools](#browser-test-tools). It creates
separate example and test databases, executes the displayed migrations and
application snippets, and exercises Alice/Bob ownership, anonymous requests,
invalid forms, competing edits, logout, restart sign-out, database outage
recovery, and a source-hidden relocated release with unchanged saved revisions.
It does not connect to a hosted service or use developer databases. Success
reports `PostgreSQL private application checks passed.`

From the framework root on an Apple Silicon Mac, use OTP 28+, rebar3, OpenSSL,
and Apple `container` 1.5+. Start the container system as described in
[Linux verification](linux-verification.md), then run:

```sh
escript scripts/test_postgres
```

This opt-in check creates a uniquely named disposable PostgreSQL 17.9 TLS
container, temporary credentials and certificates, and standalone consumers.
It executes the site's SQL, configuration and record examples and verifies a
relocated OTP release. Expect `PostgreSQL adapter checks passed.`
It cleans up owned containers and temporary files on completion or caught failure;
shared image layers remain cached. A hard interruption can leave the named
resources behind. Inspect and remove only those resources, without global prune.

The image is pinned to `postgres:17.9-bookworm` at immutable index digest
`sha256:47f917f7409eacd22fc5dfb1dee634e1b55cf0c01d1a7eb701be2227a03e0641`.
No existing database, real credentials, hosted Supabase project, or hosted CI
is used. The database runs on Linux ARM64; the application runs on native macOS.
Ordinary package EUnit checks skip database scenarios unless the disposable test
environment is supplied. Distribution integration remains separate, so unrelated
changes do not require a running PostgreSQL container.

Use [the opt-in container checks](linux-verification.md) when changing Linux
packaging or when you need a second operating-system check. Record actual runtime,
architecture, results, and measurements in the pull request; a native macOS pass
does not establish Linux behavior.
