Build **Folio**, a notebook that starts with one note and a short reminder. By the end of this chapter you can follow a request from the address bar to a line of Erlang, change the text and test what reaches the browser.

## Start a notebook {#start}

Follow [Installation](/docs/installation) for Erlang/OTP 28, rebar3 and the Ze’ev CLI. Run `zev --version` from your projects folder. The [chapter 1 checkpoint](https://github.com/hegyessy/zev-notes/tree/chapter-01) uses Ze’ev 0.15.0. To build it yourself, start in a folder that has no `folio/` directory.

@snippet folio_bootstrap "Terminal · your projects folder" terminal

The minimal project already has a layout, a stylesheet and a page for missing addresses. Keep them. Use `bin/zev` inside `folio/` so the commands use your app’s version of Ze’ev.

## Answer the first request {#route}

Replace `src/folio.erl` with this file.

@snippet folio_first "src/folio.erl"

When you open the home page, the browser asks for `GET /`. The [route](/docs/routing#route-helpers) hands the request to `first_note`. Its argument, `Ctx`, holds information about this request. The function gives Ze’ev the context, a template name and the values to display.

<details class="explainer"><summary>Read the Erlang</summary><p>The number in <code>first_note/1</code> counts arguments. <code>fun first_note/1</code> passes the function for Ze’ev to call later. <code>#{}</code> is an empty map. Our map associates two names, <code>title</code> and <code>body</code>, with text. The spelling <code>~"home"</code> creates a UTF-8 binary, the form of text Ze’ev expects here. See <a href="/docs/erlang-basics">Just enough Erlang</a> for more examples.</p></details>

Replace the home template.

@snippet folio_home "priv/views/home.mustache"

The [template](/docs/templates) reads the map under `data`. Mustache escapes the text for HTML. The browser will show one ampersand between “camera” and “a notebook”. In the page source you will find `&amp;`.

## Check the note {#check}

Replace the generated test. This asks the app for two pages without opening a network port. A status of 200 means the page was found. The missing address should return 404.

@snippet folio_first_tests "test/folio_tests.erl"

From `folio/`, run `bin/zev build` and then `bin/zev test`. The first build downloads dependencies. Expect the test to pass. Keep the generated `rebar.lock` with your project so the next build uses the same packages.

Run `bin/zev server --port 4000`. Open [the first note](http://127.0.0.1:4000/) and look for **Before the ferry**. Visit [a missing address](http://127.0.0.1:4000/missing) and use the link back home.

Change “upper deck” to “lower deck” in `src/folio.erl`, save and reload the page. The text lives in the source file for now. Restore the original wording, then type `q().` at the Erlang prompt to stop the server.

Continue with [Browse a notebook](/docs/folio-notebook) to give the ferry note its own address.
