-module(opty).
-export([start/5, start/6, stop/1, stop/2]).
-export([start_dist/5, start_dist/6, start_server/1]).

%% Clients: Number of concurrent clients in the system
%% Entries: Number of entries in the store
%% Reads: Number of read operations per transaction
%% Writes: Number of write operations per transaction
%% Time: Duration of the experiment (in secs)
%% Percentage: % of the store accessed by each client (random subset per client)

start(Clients, Entries, Reads, Writes, Time) ->
    start(Clients, Entries, Reads, Writes, Time, 100).

start(Clients, Entries, Reads, Writes, Time, Percentage) ->
    Accessed = max(1, round(Entries * Percentage / 100)),
    register(s, server:start(Entries)),
    L = startClients(Clients, [], Entries, Reads, Writes, Accessed),
    io:format("Starting: ~w CLIENTS, ~w ENTRIES, ~w RDxTR, ~w WRxTR, "
              "~w% ACCESSED (~w ENTRIES), DURATION ~w s~n",
         [Clients, Entries, Reads, Writes, Percentage, Accessed, Time]),
    timer:sleep(Time*1000),
    stop(L).

%% Distributed version: the server (and therefore the store and the validator)
%% is created in the remote Erlang instance opty-srv, on the same host as the
%% calling node, where it is registered locally as s. Clients (and so their
%% handlers) are created in the calling node and reach the server as
%% {s, 'opty-srv@Host'}. Both nodes must share the cookie and the code path.
start_dist(Clients, Entries, Reads, Writes, Time) ->
    start_dist(Clients, Entries, Reads, Writes, Time, 100).

start_dist(Clients, Entries, Reads, Writes, Time, Percentage) ->
    SrvNode = node_name('opty-srv'),
    pong = net_adm:ping(SrvNode),
    %% synchronous: returns only once s is registered on SrvNode
    ok = rpc:call(SrvNode, opty, start_server, [Entries]),
    Server = {s, SrvNode},
    Accessed = max(1, round(Entries * Percentage / 100)),
    L = startClients(Clients, [], Entries, Reads, Writes, Accessed, Server),
    io:format("Starting: ~w CLIENTS on ~w, SERVER on ~w, ~w ENTRIES, ~w RDxTR, "
              "~w WRxTR, ~w% ACCESSED, DURATION ~w s~n",
         [Clients, node(), SrvNode, Entries, Reads, Writes, Percentage, Time]),
    timer:sleep(Time*1000),
    stop(L, Server).

%% Runs on opty-srv (called through rpc). The server is spawned without a
%% link, so it outlives the temporary rpc process.
start_server(Entries) ->
    register(s, server:start(Entries)),
    ok.

node_name(Name) ->
    [_, Host] = string:split(atom_to_list(node()), "@"),
    list_to_atom(atom_to_list(Name) ++ "@" ++ Host).

stop(L) ->
    stop(L, s).

stop(L, Server) ->
    io:format("Stopping...~n"),
    stopClients(L),
    waitClients(L),
    %% wait until the server has really terminated, so that a new start
    %% (which registers s again) can follow immediately
    Ref = erlang:monitor(process, Server),
    Server ! stop,
    receive {'DOWN', Ref, process, _, _} -> ok end,
    io:format("Stopped~n").

startClients(Clients, L, Entries, Reads, Writes, Accessed) ->
    startClients(Clients, L, Entries, Reads, Writes, Accessed, s).

startClients(0, L, _, _, _, _, _) -> L;
startClients(Clients, L, Entries, Reads, Writes, Accessed, Server) ->
    Pid = client:start(Clients, Entries, Reads, Writes, Server, Accessed),
    startClients(Clients-1, [Pid|L], Entries, Reads, Writes, Accessed, Server).

stopClients([]) ->
    ok;
stopClients([Pid|L]) ->
    Pid ! {stop, self()},
    stopClients(L).

waitClients([]) ->
    ok;
waitClients(L) ->
    receive
        {done, Pid, _ClientID, _Total, _Ok} ->
            waitClients(lists:delete(Pid, L))
    end.
