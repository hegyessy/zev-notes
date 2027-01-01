# Reading a note from another writer

Treat every body as untrusted. Ze’ev 0.15.0 reserves its Markdown renderer for developer-owned documents. Folio uses Mörk 1.12.3 to parse notes and walks its syntax tree in `folio_markdown:render/1`. Both the saved page and the preview use that function. The Live component reuses it and sends at most 240 KiB of formatted content to leave room for the component controls.

- Save only the original UTF-8 source with the form’s usual LF line endings. A preview POST checks the origin and CSRF token and has no database operation. Avoid logging request bodies.
- Emit fixed elements for headings below the page title, paragraphs, emphasis, lists, read-only tasks, quotations, rules and code. Escape text, code and raw HTML with `zev_view:escape/1`. Only the finished output may be tagged as HTML or inserted into the preview.
- Allow explicit lowercase HTTPS destinations up to 2048 bytes with a host and no user information. Links open separately without a referrer. A destination may still be misleading. Reference links and blocked destinations keep their label. Images keep alternative text and never load media.
- Limit each body to 64 KiB. Each render gets a monitored process, a 300 ms deadline, a two-million-word Erlang heap limit, 32 levels of traversal and 512 KiB of rendered output. These per-render checks do not limit total server traffic or all native allocations. Keep this demo local.
- If the parser fails, the document is too complex or an unknown syntax node appears, display escaped source. On a network error the browser uses textContent. An older request cannot replace a newer draft.

Run `bin/zev test` for formatting, rejected destinations, escaping, bounds, stored text and form checks. The tutorial also runs `tools/browser/folio_preview_test.ts` against a generated notebook in Chromium and WebKit. Repeat these checks whenever the parser changes.
