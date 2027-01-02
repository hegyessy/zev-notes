-module(folio).
-behaviour(zev_app).
-export([routes/0, config/0, children/0, database/0]).

routes() ->
    [{get, ~"/healthz", fun folio_release:health/1}] ++
    zev_web:group([zev:browser()], [
        {get, ~"/login", fun folio_auth:login/1},
        {post, ~"/login", fun folio_auth:sign_in/1}
    ]) ++
    private_routes().

private_routes() ->
    Private = [zev:browser(), fun folio_auth:require/2],
    zev_web:group(Private, [
        {post, ~"/logout", fun folio_auth:sign_out/1},
        {get, ~"/sharing", fun folio_share:page/1},
        {post, ~"/sharing", fun folio_share:submit/1}
    ] ++ notebook(<<>>) ++ notebook(~"/books/:book")).

notebook(Base) ->
    People = #{~"people" => #{module => folio_people, authorize => fun folio_access:current/1}},
    Both = People#{~"preview" => #{module => folio_preview, authorize => fun folio_access:current/1}},
    Read = [folio_access:require(read)],
    Edit = [folio_access:require(edit)],
    Delete = [folio_access:require(delete)],
    History = [folio_access:require(history)],
    Routes = zev_live:components(People, [
        {get, ~"/", Read, fun index/1},
        {get, ~"/notes/:slug", Read, fun show/1}
    ]) ++ zev_live:components(Both, [
        {get, ~"/new", Edit, fun new/1},
        {post, ~"/new", Edit, fun save/1},
        {get, ~"/notes/:slug/edit", Edit, fun edit/1},
        {post, ~"/notes/:slug/edit", Edit, fun save/1}
    ]) ++ [
        {get, ~"/notes/:slug/history", History, fun history/1},
        {post, ~"/notes/:slug/history", History, fun restore/1},
        {post, ~"/notes/:slug/current", Edit, fun current/1},
        {post, ~"/notes/:slug/files", Edit, fun folio_file:start/1},
        {post, ~"/notes/:slug/files/:token/parts/:offset", Edit, fun folio_file:part/1},
        {post, ~"/notes/:slug/files/:token/finish", Edit, fun folio_file:finish/1},
        {post, ~"/notes/:slug/files/:token/cancel", Edit, fun folio_file:cancel/1},
        {post, ~"/notes/:slug/files/:token/remove", Delete, fun folio_file:remove/1},
        {get, ~"/notes/:slug/files/:token", Read, fun folio_file:download/1},
        {post, ~"/preview", Edit, fun preview/1},
        {get, ~"/notes/:slug/delete", Delete, fun confirm/1},
        {post, ~"/notes/:slug/delete", Delete, fun delete/1}
    ],
    [{Method, <<Base/binary, Path/binary>>, Checks, Handler}
     || {Method, Path, Checks, Handler} <- Routes].

config() ->
    {IP, Origin} = folio_release:listener(os:getenv("RENDER_EXTERNAL_URL")),
    #{ip => IP, request_log => false,
      static => #{include => [fun zev_live:assets/0]},
      views => #{layout => ~"layouts/site"}, error_handler => #{404 => ~"404"},
      sessions => #{store => memory, origin => Origin,
                    memory => #{idle_timeout_ms => 1800000, absolute_timeout_ms => 28800000},
                    form => #{max_bytes => 1048576}}}.

database() ->
    {zev_store, (folio_notes:options())#{seed => fun folio_notes:seed/1}}.

children() ->
    _ = folio_file:limit(),
    [#{id => folio_notes, start => {zev_pool, start_link, [folio_notes, fun folio_notes:options/0]}},
     #{id => folio_cleanup, start => {folio_cleanup, start_link, []}},
     #{id => folio_room, start => {folio_room, start_link, []}}].

scope(#{state := #{scope := Scope}}) -> Scope.
path(#{state := #{base := Base}}, Suffix) -> <<Base/binary, Suffix/binary>>.

index(Ctx) ->
    maybe
        {ok, Filters} ?= folio_search:read(Ctx),
        {ok, Page} ?= folio_notes:page(scope(Ctx), Filters),
        zev:render(Ctx, ~"home", Page#{title => ~"Notebook"})
    else
        {error, Code, Values} -> zev:render(Ctx, Code, ~"home",
            Values#{title => ~"Notebook", invalid => true, filtered => true});
        not_found -> missing(Ctx);
        unavailable -> busy()
    end.

show(Ctx) -> display(Ctx, ~"note").
edit(Ctx) -> display(Ctx, ~"editor").
confirm(Ctx) -> display(Ctx, ~"delete").

display(Ctx, Template) ->
    case folio_notes:find(scope(Ctx), zev_http:param(~"slug", Ctx)) of
        {ok, Note} when Template =:= ~"editor" -> editor(Ctx, 200, Note);
        {ok, #{title := Name} = Note} when Template =:= ~"delete" ->
            zev:render(Ctx, Template, Note#{title => <<"Delete “"/utf8, Name/binary, "”?"/utf8>>});
        {ok, Note} -> zev:render(Ctx, Template, reading(Note));
        not_found -> missing(Ctx);
        unavailable -> busy()
    end.

reading(#{body := Body, files := Files} = Row) ->
    Note = Row#{has_files => Files =/= []},
    case formatted(Body) of
        #{html := Html} -> Note#{html => {zev_html, Html}};
        Other -> maps:merge(Note, Other)
    end.

formatted(Body) ->
    case folio_markdown:render(Body) of
        {ok, Html} -> #{html => Html};
        fallback -> #{fallback => true}
    end.

preview(#{state := #{form := Form}}) ->
    Body = source(Form),
    Response = case valid_body(Form, Body) of
        true -> zev_http:json(formatted(Body));
        false -> zev_http:json(422, #{fallback => true})
    end,
    zev_http:header(~"cache-control", ~"no-store", Response).

history(Ctx) -> history(Ctx, 200).

history(Ctx, Status) ->
    case folio_notes:history(scope(Ctx), zev_http:param(~"slug", Ctx)) of
        {ok, Note} -> zev:render(Ctx, Status, ~"history", Note#{
            current_title => maps:get(title, Note), title => ~"Version history", changed => Status =:= 409});
        not_found -> missing(Ctx);
        unavailable -> busy()
    end.

restore(#{state := #{form := Form}} = Ctx) ->
    Scope = scope(Ctx),
    Slug = zev_http:param(~"slug", Ctx),
    case folio_notes:restore(Scope, Slug, maps:get(~"revision", Form, <<>>),
                             maps:get(~"version", Form, <<>>), today()) of
        {ok, _} ->
            folio_room:edited(Scope),
            zev_http:redirect(path(Ctx, <<"/notes/", Slug/binary>>));
        conflict -> history(Ctx, 409);
        not_found -> missing(Ctx);
        unavailable -> busy()
    end.

new(Ctx) -> editor(Ctx, 200, #{}).

editor(#{state := #{form := #{~"autosave" := ~"yes"}}}, Status, #{message := Message} = Draft) ->
    Field = case Draft of
        #{bad_title := true} -> title;
        #{bad_body := true} -> body;
        #{bad_tags := true} -> tags;
        _ -> null
    end,
    receipt(Status, #{message => Message, field => Field});
editor(#{params := Params} = Ctx, Status, Draft) ->
    {Action, Heading} = case Params of
        #{~"slug" := _} -> {zev_router:path(~"/notes/:slug/edit", maps:with([~"slug"], Params)), ~"Edit note"};
        _ -> {~"/new", ~"New note"}
    end,
    zev:render(Ctx, Status, ~"editor", #{title => Heading, action => path(Ctx, Action), draft => Draft,
        slug => maps:get(~"slug", Params, <<>>), max_file => folio_file:limit()}).

%% Read only after a hint. A repeated hint costs no note payload.
current(#{state := #{form := Form}} = Ctx) ->
    Seen = maps:get(~"revision", Form, <<>>),
    case folio_notes:current(scope(Ctx), zev_http:param(~"slug", Ctx)) of
        {ok, #{revision := Seen}} -> receipt(200, #{revision => Seen});
        {ok, Row} -> receipt(200, maps:with([title, tag_text, body, revision], Row));
        not_found -> missing(Ctx);
        unavailable -> busy()
    end.

save(#{state := #{form := Form}, params := Params} = Ctx) ->
    Title = maps:get(~"title", Form, <<>>),
    Body = source(Form),
    Revision = maps:get(~"revision", Form, <<>>),
    Text = maps:get(~"tags", Form, <<>>),
    Draft = #{title => Title, body => Body, revision => Revision, tag_text => Text},
    case {valid_title(Title), valid_body(Form, Body), folio_tag:parse(Text)} of
        {false, _, _} ->
            editor(Ctx, 422, Draft#{bad_title => true, message => ~"Enter a title of 1 to 120 characters without line breaks or null characters."});
        {_, false, _} ->
            editor(Ctx, 422, Draft#{bad_body => true, message => ~"Include a note body up to 64 KiB without null characters."});
        {_, _, invalid} ->
            editor(Ctx, 422, Draft#{bad_tags => true, message => ~"Use up to 8 tags of 32 characters each."});
        {true, true, {ok, Tags}} ->
            Fields = #{title => string:trim(Title), body => Body, date => today(), tags => Tags},
            Result = case Params of
                #{~"slug" := Slug} -> folio_notes:update(scope(Ctx), Slug, Revision, Fields);
                _ ->
                    case maps:get(~"attempt", Form, <<>>) of
                        <<>> -> folio_notes:create(scope(Ctx), Fields);
                        Key when byte_size(Key) =:= 32 -> folio_notes:create(scope(Ctx), Fields#{attempt => Key});
                        _ -> conflict
                    end
            end,
            case Result of
                {ok, Row} ->
                    folio_room:edited(scope(Ctx)),
                    saved(Ctx, Draft, {ok, Row#{tag_text => iolist_to_binary(lists:join(~", ", Tags))}});
                {duplicate, Existing} -> receipt(409, #{existing => Existing});
                _ -> saved(Ctx, Draft, Result)
            end
    end.

source(Form) ->
    binary:replace(maps:get(~"body", Form, <<>>), ~"\r\n", ~"\n", [global]).

valid_body(Form, Body) ->
    maps:is_key(~"body", Form) andalso byte_size(Body) =< 65536 andalso zev_model:valid(text, Body).

valid_title(Title) ->
    byte_size(Title) =< 480 andalso zev_model:valid(text, Title) andalso string:trim(Title) =/= <<>> andalso
    string:length(Title) =< 120 andalso binary:match(Title, [~"\n", ~"\r"]) =:= nomatch.

receipt(Status, Data) ->
    zev_http:header(~"cache-control", ~"no-store", zev_http:json(Status, Data)).

saved(#{state := #{form := #{~"autosave" := ~"yes"}}}, _, {ok, Row}) ->
    receipt(200, maps:with([slug, revision, title, tag_text], Row));
saved(Ctx, _, {ok, #{slug := Slug}}) ->
    zev_http:redirect(path(Ctx, <<"/notes/", Slug/binary>>));
saved(Ctx, Draft, not_found) ->
    editor(Ctx, 404, Draft#{blocked => true,
        message => ~"Note unavailable. Copy this draft before reopening the notebook."});
saved(Ctx, Draft, conflict) ->
    Message = ~"This note changed. Copy your draft before reopening the notebook.",
    editor(Ctx, 409, Draft#{message => Message, blocked => true});
saved(Ctx, Draft, unavailable) ->
    editor(Ctx, 503, Draft#{blocked => true, message => ~"Save unconfirmed. Copy this draft and check the notebook."}).

delete(#{state := #{form := Form}} = Ctx) ->
    Slug = zev_http:param(~"slug", Ctx),
    case folio_notes:delete(scope(Ctx), Slug, maps:get(~"revision", Form, <<>>)) of
        ok ->
            folio_room:edited(scope(Ctx)),
            zev_http:redirect(path(Ctx, ~"/"));
        not_found -> missing(Ctx);
        conflict -> zev:render(Ctx, 409, ~"delete", #{title => ~"Note changed", blocked => true});
        unavailable -> busy()
    end.

missing(Ctx) -> zev:render(Ctx, 404, ~"404", #{title => ~"Page not found"}).

busy() -> zev_http:text(503, ~"Notebook unavailable. Please try again.").

today() ->
    {{Year, Month, Day}, _} = calendar:universal_time(),
    iolist_to_binary(io_lib:format("~4..0B-~2..0B-~2..0B", [Year, Month, Day])).
