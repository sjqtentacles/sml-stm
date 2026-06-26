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

(* check b is `if b then () else retry ()` — drives the orElse fallback *)
val ok = Stm.orElse
  (fn () => (Stm.check (Stm.readTVar acc1 >= 1000); "rich"))
  (fn () => "poor")

(* read-modify-write helpers *)
val () = Stm.atomically (fn () => Stm.modifyTVar acc1 (fn n => n + 1))
val prev = Stm.atomically (fn () => Stm.swap acc2 0)   (* set 0, return old *)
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
- `retry ()` raises `Retry`; `check b` is `if b then () else retry ()`. Together
  they drive the `orElse` fallback: a failing `check` in the first branch rolls
  that branch back and runs the second.
- `modifyTVar tv f` is a transactional read-modify-write; `swap tv x` sets `x`
  and returns the previous value. Both participate in rollback.
- **Nested transactions**: an inner `atomically` that commits hands its undo
  entries to the enclosing transaction, so if the *outer* transaction later
  aborts, the inner writes are rolled back too.

## Scope and limitations

- **Single-threaded, no concurrency.** This is not thread-safe and provides no
  parallelism or contention handling — it gives transactional *rollback*
  semantics for sequential code, not multi-threaded isolation.
- **No read-set / version validation.** With no other thread mutating tvars
  mid-transaction, optimistic conflict detection would never fire, so it is
  deliberately absent; this is honest rollback, not an optimistic-commit loop.
- **No automatic retry/blocking.** `Retry` does not suspend and wake on a tvar
  change; it aborts the transaction (and, inside `orElse`, selects the
  fallback). Build any wait-and-retry loop yourself.
- No `always` combinator from the original STM paper (`check`/`retry` are
  provided).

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
  stm.sml     tvar + atomically + orElse + retry/check + transfer
  stm.mlb
test/
  test.sml    transfer, retry, modify/swap, check/orElse, rollback tests
```

## License

MIT. See [LICENSE](LICENSE).
