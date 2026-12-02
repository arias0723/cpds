-module(entry).
%% Forward validation: the entry keeps its value and the list of ACTIVE
%% transactions (handler pids) that have read it. No timestamp is needed.
-export([new/1]).

new(Value) ->
    spawn_link(fun() -> init(Value) end).

init(Value) ->
    entry(Value, []).

entry(Value, Readers) ->
    receive
        {read, Ref, From} ->
            From ! {Ref, self(), Value},
            entry(Value, add(From, Readers));
        {check, Tag, TxId, From} ->
            %% the validating transaction wants to write this entry: it
            %% conflicts with every OTHER active transaction that read it
            case lists:delete(TxId, Readers) of
                [] -> From ! {Tag, ok};
                _  -> From ! {Tag, abort}
            end,
            locked(Value, Readers, Tag);
        {forget, TxId} ->
            %% the transaction has finished (committed or aborted)
            entry(Value, lists:delete(TxId, Readers));
        stop ->
            ok
    end.

%% Between the check and the validator's decision no read is served, so the
%% write phase of a transaction is atomic with respect to other readers.
locked(Value, Readers, Tag) ->
    receive
        {Tag, {write, New}} ->
            entry(New, Readers);
        {Tag, release} ->
            entry(Value, Readers);
        stop ->
            ok
    end.

add(Tx, Readers) ->
    case lists:member(Tx, Readers) of
        true -> Readers;
        false -> [Tx | Readers]
    end.
