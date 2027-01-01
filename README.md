# Ze'ev

Build a web app in one Erlang module. With Ze’ev, you can see which URL opens
which page at a glance, write handlers as ordinary functions, and share a
layout across Mustache templates and HTML built in Erlang. The development
server refreshes the browser when you save a template.

## A garden site in one module

In `src/garden.erl`, three routes serve a home page, greet a visitor by name,
and show opening hours. The first two use Mustache. The greeting includes a
Zev HTML element, and the hours page is built entirely in Erlang.

```erlang
-module(garden).
-behaviour(zev_app).
-export([routes/0, config/0]).

routes() ->
    [
        zev:get(~"/", ~"home"),
        zev:get(~"/hello/:name", fun hello/1),
        zev:get(~"/hours", fun hours/1)
    ].

config() ->
    #{views => #{layout => ~"layouts/site"}, error_handler => #{404 => ~"404"}}.

hello(Ctx) ->
    Name = zev_http:param(~"name", Ctx),
    Badge = zev:fragment(zev_html:element(strong, Name)),
    zev:render(Ctx, ~"hello", #{badge => Badge}).

hours(Ctx) ->
    zev:html(Ctx, [
        zev_html:element(h1, ~"Opening hours"),
        zev_html:element(p, ~"Saturdays, 9 am to noon")
    ]).
```

Replace `priv/views/home.mustache` with the home page.

```mustache
<h1>Community Garden</h1>
<p><a href="/hello/Ada">Say hello</a> · <a href="/hours">Opening hours</a></p>
```

Create `priv/views/hello.mustache` for the greeting.

```mustache
<h1>Hello, {{data.badge}}!</h1>
<p><a href="/hours">Plan your visit</a></p>
```

Zev HTML escapes the visitor’s name before the template inserts the
`<strong>` element. All three pages use the scaffold’s shared layout.

## Try it

Ze’ev requires Erlang/OTP 28 or newer. On macOS, run
`brew tap hegyessy/tap` and `brew install hegyessy/tap/zev`. For other setups, see the
[installation guide](https://hegyessy.github.io/zev-docs/docs/installation/).

From your projects folder, create the app and add Zev HTML.

```sh
zev new garden --minimal
cd garden
bin/zev add html
```

Copy the three files above into `garden/`, then run
`bin/zev server --no-shell` from that folder. Open
[http://127.0.0.1:8080/](http://127.0.0.1:8080/) and try both links. Stop
the server with Ctrl+C.

## Documentation

Follow [Your first app](https://hegyessy.github.io/zev-docs/docs/getting-started/)
or browse the [Ze’ev guides](https://hegyessy.github.io/zev-docs/).
During early development, minor releases can include breaking changes. See
[Versions and compatibility](https://hegyessy.github.io/zev-docs/docs/versioning/).

Build a small notebook in [the Folio tutorial](docs/site/priv/views/docs/folio-first.md). Run the [local documentation site](docs/site/README.md) to see the complete files and commands.

### Upgrade an app

Read the [0.15.0 release notes](https://hegyessy.github.io/zev-docs/docs/release-0-15-0/)
before upgrading. In your app folder, stop the server and preview the changes
with `bin/zev upgrade --dry-run`. Run `bin/zev upgrade` to apply the update
and run the tests.

## Notes for agents

- When working on Ze’ev itself, start with [AGENTS.md](AGENTS.md) and the
  [documentation map](docs/README.md).
- In an app built with Ze’ev, run `bin/zev skills install` from the app folder
  to install project guidance for Codex and Claude.

Ze’ev is open source under the [BSD 3-Clause license](LICENSE). Generated
application code is yours to use under any terms.
