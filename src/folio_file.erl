-module(folio_file).
-behaviour(zev_model).
-export([schema/0, limit/0, listed/2, clear/2, expire/2,
         start/1, part/1, finish/1, cancel/1, remove/1, download/1]).

-define(CHUNK, 262144).
-define(LIFETIME, 900).

schema() ->
    #{table => attachments,
      fields => #{note_id => #{type => integer, required => true, references => folio_note},
                  token => #{type => text, required => true, unique => true},
                  writer => #{type => text, required => true},
                  filename => #{type => text, required => true},
                  total => #{type => integer, required => true},
                  received => #{type => integer, required => true},
                  expires => #{type => integer, required => true}},
      indexes => [#{on => [note_id]}, #{on => [expires]}]}.

limit() ->
    case number(list_to_binary(os:getenv("FOLIO_FILE_MIB", "8"))) of
        N when N >= 1, N =< 32 -> N * 1048576;
        _ -> error(invalid_folio_file_mib)
    end.

number(Text) when is_binary(Text), byte_size(Text) =< 10 ->
    try binary_to_integer(Text) catch error:badarg -> -1 end;
number(_) -> -1.

files(Store, Note) ->
    zev_store:all(Store, ?MODULE, #{where => #{note_id => Note}, order_by => [{id, asc}]}).

%% Only a completed transfer has a zero deadline.
listed(View, Id) ->
    maybe
        {ok, Rows} ?= files(View, Id),
        {ok, [public(Row) || #{expires := 0} = Row <- Rows]}
    end.

public(Row) -> maps:with([token, filename, total], Row).

start(#{state := #{form := Form}} = Ctx) ->
    Name = maps:get(~"filename", Form, <<>>),
    Total = number(maps:get(~"total", Form, <<>>)),
    case valid_name(Name) andalso Total > 0 andalso Total =< limit() of
        true -> run(Ctx, edit, fun(Tx, Note, Writer) ->
            maybe
                {ok, Rows} ?= files(Tx, Note),
                case length(Rows) < 8 of
                    false -> full;
                    true ->
                        Token = binary:encode_hex(crypto:strong_rand_bytes(16), lowercase),
                        maybe
                            {ok, _} ?= zev_store:create(Tx, ?MODULE, #{note_id => Note,
                                token => Token, writer => Writer, filename => Name, total => Total,
                                received => 0, expires => erlang:system_time(second) + ?LIFETIME}),
                            {ok, #{token => Token, chunk => ?CHUNK}}
                        end
                end
            end
        end);
        false -> respond(invalid)
    end;
start(_) -> respond(invalid).

valid_name(Name) ->
    byte_size(Name) =< 180 andalso zev_model:valid(text, Name) andalso
    string:trim(Name) =/= <<>> andalso Name =/= ~"." andalso Name =/= ~".." andalso
    re:run(Name, ~S"[\p{C}/\\]", [unicode, {capture, none}]) =:= nomatch.

part(#{request := #{body := Bytes, headers := #{~"content-type" := ~"application/octet-stream"}}} = Ctx) ->
    Offset = number(zev_http:param(~"offset", Ctx)),
    transfer(Ctx, fun(Tx, #{id := Id, received := N, total := Total} = Row) ->
        Size = byte_size(Bytes),
        case Offset =:= N andalso Size > 0 andalso Size =:= min(?CHUNK, Total - N) of
            false -> conflict;
            true ->
                maybe
                    {ok, _} ?= folio_part:append(Tx, Id, N, Bytes),
                    {ok, _} ?= zev_store:update(Tx, Row, #{received => N + Size,
                        expires => erlang:system_time(second) + ?LIFETIME}),
                    {ok, #{received => N + Size}}
                end
        end
    end);
part(_) -> respond(invalid).

finish(Ctx) ->
    existing(Ctx, edit, fun
        (_, #{writer := W, expires := 0} = Row, W) -> {ok, public(Row)};
        (Tx, #{writer := W, received := N, total := N, expires := E} = Row, W) ->
            case E > erlang:system_time(second) of
                true ->
                    maybe
                        {ok, Saved} ?= zev_store:update(Tx, Row, #{expires => 0}),
                        {ok, public(Saved)}
                    end;
                false -> not_found
            end;
        (_, #{writer := W}, W) -> conflict;
        (_, _, _) -> not_found
    end).

cancel(Ctx) -> transfer(Ctx, fun purge/2).

transfer(Ctx, Fun) ->
    existing(Ctx, edit, fun
        (Tx, #{writer := W, expires := E} = Row, W) ->
            case E > erlang:system_time(second) of
                true -> Fun(Tx, Row);
                false -> not_found
            end;
        (_, _, _) -> not_found
    end).

remove(#{state := #{base := Base}} = Ctx) ->
    Response = existing(Ctx, delete, fun
        (Tx, #{expires := 0} = Row, _) -> purge(Tx, Row);
        (_, _, _) -> not_found
    end),
    case Response of
        #{status := 200} ->
            Slug = zev_http:param(~"slug", Ctx),
            zev_http:redirect(<<Base/binary, "/notes/", Slug/binary>>);
        _ -> Response
    end.

download(Ctx) ->
    existing(Ctx, read, fun
        (View, #{id := Id, filename := Name, total := Size, expires := 0}, _) ->
            maybe
                {ok, Bytes} ?= folio_part:read(View, Id),
                true ?= iolist_size(Bytes) =:= Size,
                {ok, {download, Name, Bytes}}
            end;
        (_, _, _) -> not_found
    end).

existing(Ctx, Need, Fun) ->
    Token = zev_http:param(~"token", Ctx),
    run(Ctx, Need, fun(Store, Note, Writer) ->
        case zev_store:all(Store, ?MODULE, #{where => #{note_id => Note, token => Token}}) of
            {ok, [Row]} -> Fun(Store, Row, Writer);
            {ok, []} -> not_found;
            Error -> Error
        end
    end).

run(#{state := #{scope := {Writer, _} = Scope}} = Ctx, Need, Fun) ->
    Guard = zev_session:guard(Ctx),
    Result = folio_notes:attachment(Scope, zev_http:param(~"slug", Ctx), Need,
        fun(Store, Id) ->
            case Guard() of
                true -> Fun(Store, Id, Writer);
                false -> not_found
            end
        end),
    respond(Result).

respond({ok, {download, Name, Bytes}}) ->
    zev_http:response(200, #{~"content-type" => ~"application/octet-stream",
        ~"cache-control" => ~"no-store", ~"x-content-type-options" => ~"nosniff",
        ~"content-disposition" => <<"attachment; filename*=UTF-8''", (uri_string:quote(Name))/binary>>}, Bytes);
respond({ok, Data}) -> zev_http:header(~"cache-control", ~"no-store", zev_http:json(Data));
respond(ok) -> respond({ok, #{removed => true}});
respond(invalid) -> zev_http:text(422, ~"Check the filename and size.");
respond(full) -> zev_http:text(409, ~"This note already has eight files or transfers.");
respond(conflict) -> zev_http:text(409, ~"Check the transfer position.");
respond(not_found) -> zev_http:text(404, ~"File unavailable.");
respond(_) -> zev_http:text(503, ~"Storage unavailable.").

clear(Tx, Id) ->
    maybe
        {ok, Rows} ?= files(Tx, Id),
        delete(Tx, Rows)
    end.

expire(Tx, Now) ->
    maybe
        {ok, Rows} ?= zev_store:all(Tx, ?MODULE,
            #{where => [{expires, gt, 0}, {expires, lte, Now}], limit => 4}),
        delete(Tx, Rows)
    end.

delete(_, []) -> ok;
delete(Tx, [File | More]) ->
    maybe
        ok ?= purge(Tx, File),
        delete(Tx, More)
    end.

purge(Tx, #{id := Id} = Row) ->
    maybe
        ok ?= folio_part:remove(Tx, Id),
        zev_store:delete(Tx, Row)
    end.
