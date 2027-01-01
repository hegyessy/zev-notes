A template contains HTML and placeholders such as `{{data.title}}`. Your page module prepares the values; Ze'ev inserts them and escapes ordinary text. Templates use [Mustache](/docs/glossary#mustache) to display values, repeat lists and include other templates.

## Add it {#add}

Start with the [gardeners page](/docs/views#module) in `fieldnotes/`. Templates live in `priv/views/`. The page's `render/1` selects `priv/views/team.mustache` by name, leaving off the extension.

@snippet template_render "src/fieldnotes_team_page.erl · render/1"

Nested folders are fine: `~"members/show"` selects `priv/views/members/show.mustache`. While running `zev server` in development, saving the file reloads it. A packaged release uses its prepared templates; rebuild the release to update them.

## Use it {#use}

Double braces display a value. A `#` tag opens a section that repeats for each item in a list, or shows once for any other value that is present. A `^` tag shows its section when the value is absent. Seven things count as absent: a missing field, `false`, `undefined`, `null`, `nil`, an empty list (`[]`) and empty text (`~""`). Everything else is present, including `0` and an empty map. A date tuple can open a section. To display it, format it as text in your handler first. In double braces `false` displays as `false`; the other absent values display nothing.

@snippet team_basic_template "priv/views/team.mustache"

At `/teams/gardeners`, expect “Neighborhood gardeners” followed by a description and two list items. Inside `{{#data.team.members}}`, `{{name}}` and `{{role}}` refer to each member in turn. An empty list produces no list items. Add `{{^data.team.members}}No members yet.{{/data.team.members}}` after `</ul>` to show a message in that case.

`data` holds what the page returned. `state` holds what [middleware](/docs/middleware) prepared for this request, and `params` holds captured path values. The `asset` helper, used as `{{#asset}}site.css{{/asset}}`, returns a file's public URL; `assets` holds its settings. Use `{{> components/member_card}}` to include another template, as shown in [Components](/docs/components).

## Limits {#limits}

Ordinary values are escaped even with triple braces. Already-rendered content, such as a layout's `content` slot or a [fragment](/docs/components#use), passes through unchanged. On a route with [live components](/docs/live-components#components), place `{{{live}}}` for a single component or `{{{live.date}}}` for one named `date`. The route chooses the modules. Templates cannot call arbitrary Erlang functions.

Middleware can keep a cart keyed by product ID or a database handle in `state`. The renderer skips map entries whose keys appear nowhere in the template or its partials. It checks names across the whole template. If a page uses both `{{state.title}}` and `{{#data.items}}`, it also walks a list stored in `state.items`. Give large collections distinct names to avoid that extra work.

A tag names a map entry by its key, which can be a binary, a string, an atom or a whole number: `{{state.cart.1}}` shows the entry stored under `1`. Entries with other keys, such as tuples, cannot be named.

When a tag such as `{{state.clock}}` selects a function as its value, rendering stops with the error `{template_lambdas_not_supported, [state, clock]}`. The list is the path to the function: here, `clock` inside `state`. Looking up a field on a function, as in `{{state.clock.now}}`, treats the field as missing. Call the function in your page or middleware and pass its result instead.

Text shown by a tag must be UTF-8. When a tag shows text in another encoding, such as a Latin-1 name from an older database, rendering stops with `{template_value_not_utf8, [data, team, name]}`. The list is the path to the text; the error leaves out the text itself. Convert it where you read it, for example with `unicode:characters_to_binary(Name, latin1)`.

When a field is missing from the current item, Mustache looks in the enclosing sections. Supply the fields each item needs to avoid displaying an outer value by accident. A template that leaves a section unclosed, or includes a template that does not exist, stops the site from starting. The message names the file to open, such as `team.mustache`. Choose template names in your code rather than accepting them from a request.

## Go further {#next}

- [Browse a notebook](/docs/folio-notebook#pages) lists several notes and opens one.
- [Fieldnotes: pages and shared HTML](/docs/fieldnotes-pages) uses these templates in a working directory.
- [Components](/docs/components) builds reusable pieces from partials and fragments.
- [Layouts](/docs/layouts) surrounds every page with the same document.
- [Markdown](/docs/markdown) renders written content where a template would be overkill.
