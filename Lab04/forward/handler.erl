-module(handler).
%% Forward validation: the read set only needs the entries that were read
%% (to unregister the transaction from them when it ends). The handler pid
%% identifies the transaction.
-export([start/3]).

start(Client, Validator, Store) ->
    spawn_link(fun() -> init(Client, Validator, Store) end).

init(Client, Validator, Store) ->
    handler(Client, Validator, Store, [], []).

handler(Client, Validator, Store, Reads, Writes) ->
    receive
        {read, Ref, N} ->
            case lists:keyfind(N, 1, Writes) of
                {N, _, Value} ->
                    Client ! {value, Ref, Value},
                    handler(Client, Validator, Store, Reads, Writes);
                false ->
                    Entry = store:lookup(N, Store),
                    Entry ! {read, Ref, self()},   % registers us as a reader
                    handler(Client, Validator, Store, Reads, Writes)
            end;
        {Ref, Entry, Value} when is_reference(Ref) ->
            Client ! {value, Ref, Value},
            handler(Client, Validator, Store, [Entry|Reads], Writes);
        {write, N, Value} ->
            Entry = store:lookup(N, Store),
            Added = lists:keystore(N, 1, Writes, {N, Entry, Value}),
            handler(Client, Validator, Store, Reads, Added);
        {commit, Ref} ->
            Validator ! {validate, Ref, self(), Reads, Writes, Client};
        abort ->
            ok
    end.
