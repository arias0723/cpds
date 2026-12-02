# Lab04 — Opty (optimistic concurrency control in Erlang)

`src/` is the completed statement code (backward validation) plus the client
change for per-client subsets and the distributed `opty`. `forward/` holds the
three modules that change for forward validation (`entry`, `handler`,
`validator`); they are compiled *over* `src/`.

## 1. Compile and run locally

```bash
cd Lab04
mkdir -p build/backward build/forward
erlc -o build/backward src/*.erl                                  # backward validation
erlc -o build/forward src/*.erl && erlc -o build/forward forward/*.erl   # forward validation
erl -pa build/backward
```
```erlang
%% Clients, Entries, Reads, Writes, Seconds [, % of the store accessed per client]
1> opty:start(4, 1000, 4, 4, 5).
2> opty:start(4, 1000, 4, 4, 5, 10).    % each client uses its own random 10 % subset
```

## 2. Distributed run (server on opty-srv)

Two terminals in `Lab04`, same cookie and code path. Use `@localhost` if a plain
`-sname` gives `pang` (host name resolving to a LAN IP):

```bash
erl -sname opty-srv@localhost -setcookie opty -pa build/backward   # terminal 1: server node
erl -sname opty@localhost     -setcookie opty -pa build/backward   # terminal 2: clients
```
```erlang
(opty@localhost)1> opty:start_dist(4, 1000, 4, 4, 5).
(opty@localhost)2> opty:start_dist(4, 1000, 4, 4, 5, 10).
```

`start_dist` creates the server on `opty-srv` (registered there as `s`), waits until
it is registered, starts the clients locally, and stops everything at the end.

## 3. Correctness tests

```bash
erlc -o build/backward experiments/occ_test.erl
erl -noshell -pa build/backward -eval 'occ_test:run(8, 2000), occ_test:pair(4, 4, 3000), halt().'
```

* `run/2`: lost-update test (read entry 1, write value+1): the final value must equal the number of commits.
* `pair/3`: writers set entries 1 and 2 to the same value, readers read both: no committed reader may see different values.

Use `build/forward` (after compiling `occ_test` into it) to test forward validation.

## 4. Reproduce the report's experiments

```bash
cd Lab04
experiments/run_experiments.sh 3 3      # 74 configs x 3 trials x 3 s, sequential, ~13 min
python3 experiments/summarize.py        # -> experiments/summary.csv
latexmk -pdf report.tex
```
