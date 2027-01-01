-module(folio_markdown).
-export([render/1]).

%% No parser output goes directly to a template. Only this module emits markup.
render(Source) when is_binary(Source), byte_size(Source) =< 65536 ->
    {Pid, Ref} = spawn_opt(fun() ->
        Result = try format(Source) catch _:_ -> fallback end,
        exit({preview, Result})
    end, [monitor, {max_heap_size, #{size => 2000000, error_logger => false}}]),
    receive
        {'DOWN', Ref, process, Pid, {preview, Result}} -> Result;
        {'DOWN', Ref, process, Pid, _} -> fallback
    after 300 ->
        exit(Pid, kill),
        demonitor(Ref, [flush]),
        fallback
    end;
render(_) -> fallback.

format(Source) ->
    Options = mork:tasklists(mork:footnotes(mork:configure(), false), true),
    {document, _, Blocks, _, _} = mork:parse_with_options(Options, Source),
    Html = render_items(Blocks, 0),
    true = iolist_size(Html) =< 524288,
    {ok, iolist_to_binary(Html)}.

render_items(Items, Depth) when Depth < 32 ->
    [element_html(Item, Depth + 1) || Item <- Items].

element_html({heading, N, _, _, Items}, D) when N >= 1, N =< 6 ->
    wrap([$h, $0 + min(6, N + 1)], render_items(Items, D));
element_html({paragraph, _, Items}, D) -> wrap("p", render_items(Items, D));
element_html({strong, Items}, D) -> wrap("strong", render_items(Items, D));
element_html({emphasis, Items}, D) -> wrap("em", render_items(Items, D));
element_html({strikethrough, Items}, D) -> wrap("del", render_items(Items, D));
element_html({block_quote, Items}, D) -> wrap("blockquote", render_items(Items, D));
element_html({bullet_list, _, Items}, D) -> wrap("ul", render_items(Items, D));
element_html({ordered_list, _, Items, none}, D) -> wrap("ol", render_items(Items, D));
element_html({ordered_list, _, Items, {some, N}}, D) when is_integer(N), N >= 0 ->
    [~"<ol start=\"", integer_to_binary(N), ~"\">", render_items(Items, D), ~"</ol>"];
element_html({list_item, Items, _, _}, D) -> wrap("li", render_items(Items, D));
element_html({checkbox, true}, _) -> ~"<input type=checkbox disabled checked aria-label=\"Completed\">";
element_html({checkbox, false}, _) -> ~"<input type=checkbox disabled aria-label=\"Not completed\">";
element_html({code, _, Text}, _) -> wrap("pre", wrap("code", zev_view:escape(Text)));
element_html({code_span, Text}, _) -> wrap("code", zev_view:escape(Text));
element_html({delim, Mark, N, _, _}, _) when N > 0, N =< 65536, byte_size(Mark) =:= 1 ->
    zev_view:escape(binary:copy(Mark, N));
element_html({text, Text}, _) -> zev_view:escape(Text);
element_html({raw_html, Text}, _) -> zev_view:escape(Text);
element_html({html_block, Text}, _) -> wrap("pre", zev_view:escape(Text));
element_html({full_image, Alt, _}, D) -> render_items(Alt, D);
element_html({ref_image, Alt, _}, D) -> render_items(Alt, D);
element_html({ref_link, Label, _}, D) -> render_items(Label, D);
element_html({full_link, Label, {link_data, {_, Url}, _}}, D) -> safe_link(Url, render_items(Label, D));
element_html({autolink, Url, _}, _) -> safe_link(Url, zev_view:escape(Url));
element_html({email_autolink, Text}, _) -> zev_view:escape(Text);
element_html(thematic_break, _) -> ~"<hr>";
element_html(hard_break, _) -> ~"<br>";
element_html(soft_break, _) -> ~"\n";
element_html(newline, _) -> [];
element_html(empty, _) -> [].

wrap(Tag, Content) -> ["<", Tag, ">", Content, "</", Tag, ">"].

safe_link(<<"https://", _/binary>> = Url, Label) when byte_size(Url) =< 2048 ->
    case uri_string:parse(Url) of
        #{host := Host} = Parts when Host =/= <<>>, not is_map_key(userinfo, Parts) ->
            [~"<a rel=\"noreferrer\" target=\"_blank\" href=\"", zev_view:escape(Url), ~"\">", Label, ~"</a>"];
        _ -> Label
    end;
safe_link(_, Label) -> Label.
