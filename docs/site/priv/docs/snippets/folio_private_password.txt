-module(folio_password).
-export([hash/1, verify/2, dummy/0]).

-define(ITERATIONS, 600000).
-define(MAX_PASSWORD_BYTES, 1024).

hash(Password) ->
    case characters(Password) of
        Chars when is_list(Chars), length(Chars) >= 15 ->
            Salt = crypto:strong_rand_bytes(16),
            Hash = derive(Password, Salt),
            {ok, encode(Salt, Hash)};
        _ -> {error, invalid_password}
    end.

verify(Password, Credential) ->
    case {characters(Password), decode(Credential)} of
        {Chars, {ok, Salt, Hash}} when is_list(Chars) ->
            crypto:hash_equals(Hash, derive(Password, Salt));
        _ -> false
    end.

%% Public dummy metadata: unknown accounts still perform one ordinary KDF.
%% This is not an account and can never authenticate a user.
dummy() ->
    ~"folio-pbkdf2-sha256$1$600000$AAAAAAAAAAAAAAAAAAAAAA==$f+XMJ3Pd3IuuAjKtWCRYnNvKIR+Ujn9dLXTQXLgN2ss=".

derive(Password, Salt) ->
    crypto:pbkdf2_hmac(sha256, Password, Salt, ?ITERATIONS, 32).

characters(Password) when is_binary(Password), byte_size(Password) =< ?MAX_PASSWORD_BYTES ->
    case unicode:characters_to_list(Password, utf8) of
        Chars when is_list(Chars) -> Chars;
        _ -> invalid
    end;
characters(_) -> invalid.

encode(Salt, Hash) ->
    iolist_to_binary([~"folio-pbkdf2-sha256$1$600000$",
        base64:encode(Salt), $$, base64:encode(Hash)]).

%% Only this application's current format is accepted. Stored metadata cannot
%% ask the verifier to allocate arbitrary memory or run arbitrary work factors.
decode(<<"folio-pbkdf2-sha256$1$600000$", Encoded/binary>>)
        when byte_size(Encoded) =:= 69 ->
    try
        [Salt64, Hash64] = binary:split(Encoded, ~"$"),
        Salt = base64:decode(Salt64),
        Hash = base64:decode(Hash64),
        case {byte_size(Salt), byte_size(Hash), encode(Salt, Hash)} of
            {16, 32, <<"folio-pbkdf2-sha256$1$600000$", Encoded/binary>>} ->
                {ok, Salt, Hash};
            _ -> invalid
        end
    catch _:_ -> invalid end;
decode(_) -> invalid.
