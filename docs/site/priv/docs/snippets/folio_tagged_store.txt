-module(folio_notes).
-export([options/0, seed/1, page/1, find/1, create/1, update/3, delete/2]).

options() ->
    File = case os:getenv("ZEV_DATABASE", "") of
        "" -> "data/folio.sqlite3";
        Path -> Path
    end,
    #{database => File, models => [folio_note, folio_tag]}.

%% The offline seed command calls this inside a single transaction.
seed(Store) ->
    seed(Store, lists:reverse(folio_samples:notes()), 1).

seed(_, [], _) -> ok;
seed(Store, [#{slug := Slug} = Sample | Rest], Rank) ->
    case lookup(Store, Slug) of
        {ok, _} -> seed(Store, Rest, Rank + 1);
        not_found ->
            maybe
                {ok, _} ?= zev_store:create(Store, folio_note, Sample#{modified => Rank}),
                seed(Store, Rest, Rank + 1)
            end;
        Error -> Error
    end.

page(Filters) ->
    run(fun(Store) ->
        zev_store:snapshot(Store, fun(View) -> folio_search:page(View, Filters) end)
    end).

find(Slug) ->
    run(fun(Store) ->
        zev_store:snapshot(Store, fun(View) ->
            maybe
                {ok, Row} ?= lookup(View, Slug),
                {ok, folio_tag:present(Row, <<>>)}
            end
        end)
    end).

lookup(Store, Slug) ->
    case zev_store:all(Store, folio_note, #{where => #{slug => Slug}, limit => 1, include => [tags]}) of
        {ok, [Note]} -> {ok, Note};
        {ok, []} -> not_found;
        Error -> Error
    end.

create(Fields) ->
    Slug = binary:encode_hex(crypto:strong_rand_bytes(16), lowercase),
    write(fun(Tx) ->
        maybe
            {ok, Row} ?= zev_store:create(Tx, folio_note, (stamp(Fields))#{slug => Slug}),
            ok ?= folio_tag:add(Tx, maps:get(id, Row), maps:get(tags, Fields)),
            {ok, Row}
        end
    end).

write(Fun) ->
    run(fun(Store) -> zev_store:transaction(Store, Fun) end).

stamp(Fields) ->
    (maps:with([title, body, date], Fields))#{modified => erlang:system_time(microsecond)}.

update(Slug, Revision, Fields) ->
    change(Slug, Revision, fun(Tx, Note) ->
        maybe
            {ok, Row} ?= zev_store:update(Tx, Note, stamp(Fields)),
            ok ?= folio_tag:add(Tx, maps:get(id, Row), maps:get(tags, Fields)),
            {ok, Row}
        end
    end).

delete(Slug, Revision) ->
    change(Slug, Revision, fun zev_store:delete/2).

change(Slug, Revision, Write) ->
    write(fun(Tx) ->
        case lookup(Tx, Slug) of
            {ok, #{'__meta__' := #{revision := Revision}, tags := Tags} = Note} ->
                maybe
                    ok ?= folio_tag:remove(Tx, Tags),
                    Write(Tx, Note)
                end;
            {ok, _} -> conflict;
            not_found -> conflict;
            Error -> Error
        end
    end).

run(Fun) ->
    case zev_pool:run(?MODULE, #{wait => 500}, Fun) of
        {ok, #{'__meta__' := #{revision := Rev}} = Row} -> {ok, Row#{revision => Rev}};
        {error, conflict} -> conflict;
        {error, _} -> unavailable;
        Result -> Result
    end.
