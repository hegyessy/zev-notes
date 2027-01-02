-module(folio_auth).
-export([require/2, login/1, sign_in/1, sign_out/1]).

require(Ctx, Next) ->
    case zev_session:get(writer, Ctx) of
        undefined ->
            case Ctx of
                #{request := #{method := ~"POST"}} -> zev_http:text(403, ~"Sign in again.");
                _ -> zev_http:redirect(~"/login")
            end;
        Name -> Next(zev_http:assign(writer, Name, Ctx))
    end.

login(Ctx) ->
    case zev_session:get(writer, Ctx) of
        undefined -> zev:render(Ctx, ~"login", #{title => ~"Sign in"});
        _ -> zev_http:redirect(~"/")
    end.

%% Only one expensive password check at a time on the small instance.
sign_in(Ctx) ->
    try register(folio_sign_in, self()) of
        true ->
            try authenticate(Ctx)
            after unregister(folio_sign_in) end
    catch error:badarg -> zev_http:text(429, ~"Sign-in busy. Please try again.")
    end.

authenticate(#{state := #{form := Form}} = Ctx) ->
    Name = maps:get(~"username", Form, <<>>),
    Password = maps:get(~"password", Form, <<>>),
    Account = zev_pool:run(folio_notes, #{wait => 500}, fun(Store) ->
        folio_writer:find(Store, Name)
    end),
    %% Release the connection before doing the password check.
    case folio_writer:verify(Account, Password) of
        {ok, Writer} ->
            zev_session:renew(#{writer => Writer}, zev_http:redirect(~"/"));
        error ->
            zev:render(Ctx, 422, ~"login", #{title => ~"Sign in", rejected => true});
        {error, unavailable} -> zev_http:text(503, ~"Sign-in unavailable. Please try again.")
    end.

sign_out(_) ->
    zev_session:clear(zev_http:redirect(~"/login")).
