# sml-stm

[![CI](https://github.com/sjqtentacles/sml-stm/actions/workflows/ci.yml/badge.svg)](https://github.com/sjqtentacles/sml-stm/actions/workflows/ci.yml)

A **single-threaded** software-transactional-memory-style API for Standard ML.
Provides transactional variables (`tvar`) and `atomically` blocks with genuine
**all-or-nothing rollback**: if a transaction raises (including `Retry`), every
write it performed is undone via an undo log. Inspired by Haskell's STM, but
without concurrency — see the limitations.

## API sketch

```sml
(* Create transactional variables *)
val acc1 : int Stm.tvar = Stm.newTVar 1000
val acc2 : int Stm.tvar = Stm.newTVar  500

(* Atomic transfer — either both updates happen or neither *)
val () = Stm.atomically (fn () =>
  Stm.transfer (acc1, acc2, 200))

(* Read outside a transaction (snapshot) *)
val bal = Stm.readTVar acc1   (* 800 *)

(* orElse: retry first branch, fall back to second *)
val result = Stm.orElse
  (fn () => if Stm.readTVar acc1 < 0 then raise Stm.Retry else "ok")
  (fn () => "fallback")
```

## Semantics

- `atomically f` runs `f`; on success its writes commit. If `f` raises **any**
  exception (including `Retry`), all tvar writes made inside the transaction are
  rolled back to their pre-transaction values and the exception propagates.
- `atomically` does **not** block or automatically re-run. It is not an
  "optimistic-commit-and-validate" loop and there is no wait-for-change: a
  `Retry` simply rolls back and re-raises, leaving the caller to decide.
- `orElse t1 t2` runs `t1` as its own transaction; if `t1` raises `Retry` it is
  rolled back fully (so none of its writes leak) and `t2` is run.
- **Nested transactions**: an inner `atomically` that commits hands its undo
  entries to the enclosing transaction, so if the *outer* transaction later
  aborts, the inner writes are rolled back too.

## Known limitations

- **Single-threaded, no concurrency.** This is not thread-safe and provides no
  parallelism or contention handling — it gives transactional *rollback*
  semantics for sequential code, not multi-threaded isolation.
- **No automatic retry/blocking.** `Retry` does not suspend and wake on a tvar
  change; it aborts the transaction. Build any retry loop yourself.
- No `always` / `check` combinators from the original STM paper.

## Installing with smlpkg

```sh
smlpkg add github.com/sjqtentacles/sml-stm
smlpkg sync
```

Reference from your `.mlb`:

```
lib/github.com/sjqtentacles/sml-stm/stm.mlb
```

## Building and testing

```sh
make test        # MLton
make test-poly   # Poly/ML
make all-tests   # both
make clean
```

## Project layout

```
sml.pkg
Makefile
lib/github.com/sjqtentacles/sml-stm/
  stm.sig     STM signature
  stm.sml     tvar + atomically + orElse + transfer
  stm.mlb
test/
  test.sml    transfer, retry, and orElse tests
```

## License

MIT. See [LICENSE](LICENSE).
