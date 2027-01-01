-module(folio_search).
-export([read/1, page/3]).

-define(SIZE, 10).

read(Ctx) ->
    case zev_http:query(Ctx) of
        {ok, Fields} -> filters(Fields);
        {error, Code} -> {error, Code, #{}}
    end.

filters(Fields) ->
    Q = maps:get(~"q", Fields, <<>>),
    Text = maps:get(~"tag", Fields, <<>>),
    Valid = byte_size(Q) =< 480 andalso string:length(Q) =< 120 andalso
        binary:match(Q, [<<0>>, ~"\r", ~"\n"]) =:= nomatch,
    case {Valid, tag(Text), position(Fields)} of
        {true, {ok, Tag}, {ok, Position}} ->
            {ok, #{q => Q, tag => Tag, position => Position}};
        {_, TagResult, _} ->
            {error, 400, #{q => Q, tag => Text, bad_query => not Valid, bad_tag => TagResult =:= invalid}}
    end.

tag(<<>>) -> {ok, <<>>};
tag(Text) ->
    case folio_tag:parse(Text) of
        {ok, [Name]} -> {ok, Name};
        _ -> invalid
    end.

position(#{~"older" := _, ~"newer" := _}) -> invalid;
position(#{~"older" := Id}) -> cursor(lt, Id);
position(#{~"newer" := Id}) -> cursor(gt, Id);
position(_) -> {ok, first}.

cursor(Op, Id) when byte_size(Id) =< 19 ->
    try binary_to_integer(Id) of
        N when N > 0, N =< 9223372036854775807 -> {ok, {Op, N}};
        _ -> invalid
    catch error:badarg -> invalid
    end;
cursor(_, _) -> invalid.

page(View, Owner, #{q := Q, tag := Tag, position := Position} = Filters) ->
    Scope = [{owner, eq, Owner}],
    Where = case Tag of
        <<>> -> Scope;
        _ -> [{tags, any, #{name => Tag}} | Scope]
    end,
    Query = #{search => #{fields => [title, body], text => Q}, where => Where},
    {Order, Range} = case Position of
        first -> {desc, Where};
        {lt, Id} -> {desc, [{id, lt, Id} | Where]};
        {gt, Id} -> {asc, [{id, gt, Id} | Where]}
    end,
    Page = Query#{where => Range, order_by => [{id, Order}], include => [tags], limit => ?SIZE},
    maybe
        {ok, Rows} ?= zev_store:all(View, folio_note, Page),
        Notes = case Order of desc -> Rows; asc -> lists:reverse(Rows) end,
        {ok, Links} ?= links(View, Query, Notes, Filters),
        {ok, Links#{notes => [folio_tag:present(N, Q) || N <- Notes], q => Q, tag => Tag,
                    filtered => Q =/= <<>> orelse Tag =/= <<>> orelse Position =/= first}}
    end.

links(_, _, [], _) -> {ok, #{}};
links(View, Query, [First | _] = Notes, Filters) ->
    maybe
        {ok, Newer} ?= more(View, Query, Filters, gt, ~"newer", maps:get(id, First)),
        {ok, Older} ?= more(View, Query, Filters, lt, ~"older", maps:get(id, lists:last(Notes))),
        {ok, #{newer => Newer, older => Older}}
    end.

more(View, #{where := Where} = Query, #{q := Q, tag := Tag}, Op, Name, Id) ->
    Probe = Query#{where => [{id, Op, Id} | Where], limit => 1},
    case zev_store:all(View, folio_note, Probe) of
        {ok, []} -> {ok, false};
        {ok, [_]} ->
            Pairs = [{~"q", Q}, {~"tag", Tag}, {Name, integer_to_binary(Id)}],
            Encoded = uri_string:compose_query([{K, V} || {K, V} <- Pairs, V =/= <<>>]),
            {ok, <<"/?", Encoded/binary>>};
        Error -> Error
    end.
