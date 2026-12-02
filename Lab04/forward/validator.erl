-module(validator).
%% Forward validation: the WRITE set of the validating transaction is checked
%% against the transactions that are still active and have read those entries.
%% On a conflict the validating transaction is aborted (the active readers go
%% on). Read-only transactions therefore always commit.
-export([start/0]).

start() ->
    spawn_link(fun() -> init() end).

init()->
    validator().

validator() ->
    receive
        {validate, Ref, TxId, Reads, Writes, Client} ->
            Tag = make_ref(),
            Entries = [Entry || {_, Entry, _} <- Writes],
            send_write_checks(Entries, TxId, Tag),
            %% every checked entry is now locked until it gets our decision
            case check_writes(length(Entries), Tag) of
                ok ->
                    update(Writes, Tag),
                    Client ! {Ref, ok};
                abort ->
                    release(Entries, Tag),
                    Client ! {Ref, abort}
            end,
            %% the transaction is no longer active
            lists:foreach(fun(Entry) -> Entry ! {forget, TxId} end,
                          lists:usort(Reads)),
            validator();
        stop ->
            ok;
        _Old ->
            validator()
    end.

update(Writes, Tag) ->
    lists:foreach(fun({_, Entry, Value}) ->
                      Entry ! {Tag, {write, Value}}
                  end,
                  Writes).

release(Entries, Tag) ->
    lists:foreach(fun(Entry) -> Entry ! {Tag, release} end, Entries).

send_write_checks(Entries, TxId, Tag) ->
    Self = self(),
    lists:foreach(fun(Entry) ->
                      Entry ! {check, Tag, TxId, Self}
                  end,
                  Entries).

check_writes(0, _) ->
    ok;
check_writes(N, Tag) ->
    receive
        {Tag, ok} ->
            check_writes(N-1, Tag);
        {Tag, abort} ->
            abort
    end.
