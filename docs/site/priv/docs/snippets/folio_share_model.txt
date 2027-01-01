-module(folio_share).
-behaviour(zev_model).
-export([schema/0, role/2, change/3, page/1, submit/1]).

schema() ->
    #{table => memberships,
      fields => #{pair => #{type => text, required => true, unique => true},
                  book => #{type => text, required => true},
                  member => #{type => text, required => true},
                  role => #{type => text, required => true},
                  expires => #{type => integer, required => true}},
      indexes => [#{on => [book]}, #{on => [member]}]}.

%% A positive deadline is a pending invitation. Only acceptance sets zero.
role(_, {Name, Name}) -> owner;
role(Store, {Writer, Book}) ->
    case lookup(Store, Book, Writer) of
        {ok, #{expires := 0, role := ~"editor"}} -> editor;
        {ok, #{expires := 0, role := ~"reader"}} -> reader;
        {error, _} -> unavailable;
        _ -> denied
    end.

lookup(Store, Book, Member) ->
    case zev_store:all(Store, ?MODULE, #{where => #{book => Book, member => Member}, limit => 1}) of
        {ok, [Row]} -> {ok, Row};
        {ok, []} -> not_found;
        Error -> Error
    end.

page(#{state := #{writer := Name}} = Ctx) ->
    Result = zev_pool:run(folio_notes, #{wait => 500}, fun(Store) ->
        zev_store:snapshot(Store, fun(View) ->
            maybe
                {ok, Out} ?= zev_store:all(View, ?MODULE, #{where => #{book => Name}, order_by => [{member, asc}]}),
                {ok, In} ?= zev_store:all(View, ?MODULE, #{where => #{member => Name}, order_by => [{book, asc}]}),
                Now = erlang:system_time(second),
                {ok, #{title => ~"Sharing", outgoing => [item(R, Now) || R <- Out],
                       incoming => [item(R, Now) || #{expires := E} = R <- In, E =:= 0 orelse E > Now]}}
            end
        end)
    end),
    case Result of
        {ok, Data} -> zev:render(Ctx, ~"sharing", Data);
        _ -> busy()
    end.

item(#{'__meta__' := #{revision := Rev}, expires := E, role := Role} = Row, Now) ->
    Row#{revision => Rev, active => E =:= 0, expired => E > 0 andalso E =< Now,
         editor => Role =:= ~"editor"}.

submit(#{state := #{writer := Name, form := Form}} = Ctx) ->
    Result = zev_pool:run(folio_notes, #{wait => 500}, fun(Store) ->
        zev_store:transaction(Store, fun(Tx) -> change(Tx, Name, Form) end)
    end),
    case Result of
        ok -> zev_http:redirect(~"/sharing");
        {ok, _} -> zev_http:redirect(~"/sharing");
        invalid -> problem(Ctx, 422, ~"Choose another local writer and a valid role.");
        stale -> problem(Ctx, 409, ~"Access changed or the invitation expired. Check the list.");
        {error, Reason} when Reason =:= conflict; Reason =:= unique -> problem(Ctx, 409, ~"Check the current sharing list.");
        _ -> busy()
    end.

problem(Ctx, Code, Message) ->
    zev:render(Ctx, Code, ~"sharing", #{title => ~"Sharing", message => Message}).

busy() -> zev_http:text(503, ~"Sharing unavailable. Check the current list before retrying.").

change(Tx, Name, #{~"action" := ~"invite", ~"peer" := Other, ~"role" := Role})
        when Other =/= Name, Role =:= ~"reader" orelse Role =:= ~"editor" ->
    case folio_writer:find(Tx, Other) of
        {ok, _} ->
            Now = erlang:system_time(second),
            Fields = #{role => Role, expires => Now + 86400},
            case lookup(Tx, Name, Other) of
                not_found ->
                    %% Writer names never contain a colon.
                    zev_store:create(Tx, ?MODULE, Fields#{book => Name, member => Other,
                        pair => <<Name/binary, ":", Other/binary>>});
                {ok, #{expires := E} = Old} when E > 0, E =< Now ->
                    zev_store:update(Tx, Old, Fields);
                {ok, _} -> stale;
                Error -> Error
            end;
        not_found -> invalid;
        Error -> Error
    end;
change(Tx, Name, #{~"action" := Action, ~"peer" := Other, ~"revision" := Rev})
        when byte_size(Other) =< 24, Other =/= Name ->
    {Book, Member} = case Action of
        ~"accept" -> {Other, Name};
        ~"leave" -> {Other, Name};
        _ -> {Name, Other}
    end,
    case lookup(Tx, Book, Member) of
        {ok, #{'__meta__' := #{revision := Rev}} = Row} -> apply_change(Tx, Row, Action);
        {error, _} = Error -> Error;
        _ -> stale
    end;
change(_, _, _) -> invalid.

apply_change(Tx, #{expires := E} = Row, ~"accept") ->
    case E > erlang:system_time(second) of
        true -> zev_store:update(Tx, Row, #{expires => 0});
        false -> stale
    end;
apply_change(Tx, Row, Action) when Action =:= ~"leave"; Action =:= ~"revoke" ->
    zev_store:delete(Tx, Row);
apply_change(Tx, #{expires := 0} = Row, Role) when Role =:= ~"reader"; Role =:= ~"editor" ->
    zev_store:update(Tx, Row, #{role => Role});
apply_change(_, _, _) -> invalid.
