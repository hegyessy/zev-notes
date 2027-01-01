-module(folio_notes).
-export([options/0, seed/1, page/2, find/2, current/2, create/2, update/4, delete/3]).

options() ->
    File = case os:getenv("ZEV_DATABASE", "") of
        "" -> "data/folio.sqlite3";
        Path -> Path
    end,
    #{database => File, models => [folio_note, folio_tag, folio_writer, folio_share]}.

%% The offline seed command calls this inside a single transaction.
seed(Store) ->
    seed(Store, lists:reverse(folio_samples:notes()), 1).

seed(_, [], _) -> ok;
seed(Store, [#{slug := Slug} = Sample | Rest], Rank) ->
    case lookup(Store, ~"owner", Slug) of
        {ok, _} -> seed(Store, Rest, Rank + 1);
        not_found ->
            maybe
                {ok, _} ?= zev_store:create(Store, folio_note, Sample#{owner => ~"owner", modified => Rank}),
                seed(Store, Rest, Rank + 1)
            end;
        Error -> Error
    end.

page(Scope, Filters) ->
    read(Scope, read, fun(View, Owner) -> folio_search:page(View, Owner, Filters) end).

find(Scope, Slug) ->
    find(Scope, Slug, read).

current(Scope, Slug) ->
    find(Scope, Slug, edit).

find(Scope, Slug, Need) ->
    read(Scope, Need, fun(View, Owner) ->
        maybe
            {ok, Row} ?= lookup(View, Owner, Slug),
            {ok, folio_tag:present(Row, <<>>)}
        end
    end).

read(Scope, Need, Fun) ->
    run(fun(Store) ->
        zev_store:snapshot(Store, fun(View) ->
            folio_access:with_book(View, Scope, Need, fun(Owner) -> Fun(View, Owner) end)
        end)
    end).

lookup(Store, Owner, Slug) ->
    case zev_store:all(Store, folio_note, #{where => #{owner => Owner, slug => Slug}, limit => 1, include => [tags]}) of
        {ok, [Note]} -> {ok, Note};
        {ok, []} -> not_found;
        Error -> Error
    end.

create(Scope, Fields) ->
    Slug = binary:encode_hex(crypto:strong_rand_bytes(16), lowercase),
    write(Scope, edit, fun(Tx, Owner) ->
        maybe
            {ok, Row} ?= zev_store:create(Tx, folio_note, (stamp(Fields))#{owner => Owner, slug => Slug}),
            ok ?= folio_tag:add(Tx, maps:get(id, Row), maps:get(tags, Fields)),
            {ok, Row}
        end
    end).

write(Scope, Need, Fun) ->
    run(fun(Store) ->
        zev_store:transaction(Store, fun(Tx) ->
            folio_access:with_book(Tx, Scope, Need, fun(Owner) -> Fun(Tx, Owner) end)
        end)
    end).

stamp(Fields) ->
    (maps:with([title, body, date], Fields))#{modified => erlang:system_time(microsecond)}.

update(Scope, Slug, Revision, Fields) ->
    change(Scope, edit, Slug, Revision, fun(Tx, Note) ->
        maybe
            {ok, Row} ?= zev_store:update(Tx, Note, stamp(Fields)),
            ok ?= folio_tag:add(Tx, maps:get(id, Row), maps:get(tags, Fields)),
            {ok, Row}
        end
    end).

delete(Scope, Slug, Revision) ->
    change(Scope, delete, Slug, Revision, fun zev_store:delete/2).

change(Scope, Need, Slug, Revision, Write) ->
    write(Scope, Need, fun(Tx, Owner) ->
        case lookup(Tx, Owner, Slug) of
            {ok, #{'__meta__' := #{revision := Revision}, tags := Tags} = Note} ->
                maybe
                    ok ?= folio_tag:remove(Tx, Tags),
                    Write(Tx, Note)
                end;
            {ok, _} -> conflict;
            not_found -> not_found;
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
