-module(folio_preview).
-behaviour(zev_live).
-export([mount/1, handle_event/3, render/1]).

mount(_) -> {ok, {0, fallback}}.

handle_event(~"preview", #{~"body" := Body, ~"ticket" := Ticket}, State)
        when is_binary(Body), byte_size(Body) =< 65536,
             is_binary(Ticket), byte_size(Ticket) =< 15 ->
    try binary_to_integer(Ticket) of
        N when N > 0 ->
            Result = case folio_markdown:render(Body) of
                {ok, Html} when byte_size(Html) =< 245760 -> Html;
                _ -> fallback
            end,
            {ok, {N, Result}};
        _ -> {ok, State}
    catch error:badarg -> {ok, State} end;
handle_event(_, _, State) -> {ok, State}.

%% The copy is a separate form. Live never owns the writer's textarea.
render({Ticket, Result}) ->
    [~"""
     <form id="format" data-zev-change="preview" autocomplete="off">
       <textarea id="copy" name="body"></textarea>
       <input id="ticket" name="ticket">
     </form>
     """,
     case Result of
         fallback -> [];
         Html -> [~B|<div data-ticket="|, integer_to_binary(Ticket), ~B|">|, Html, ~"</div>"]
     end].
