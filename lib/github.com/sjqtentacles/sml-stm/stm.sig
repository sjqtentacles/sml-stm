(* stm.sig — software transactional memory (single-threaded model). *)

signature STM =
sig
  type 'a tvar
  exception Retry

  val newTVar : 'a -> 'a tvar
  val readTVar : 'a tvar -> 'a
  val writeTVar : 'a tvar -> 'a -> unit

  (* read-modify-write in one transactional step *)
  val modifyTVar : 'a tvar -> ('a -> 'a) -> unit
  (* Strict variant: forces the new value before writing it, so a thunk that
     raises does so during the transaction (and is rolled back) rather than
     leaving a deferred exception in the tvar. On the eager `'a ref` rep this
     is observably the same as `modifyTVar`, but the contract is stricter. *)
  val modifyTVar' : 'a tvar -> ('a -> 'a) -> unit
  (* set a new value and return the old one *)
  val swap : 'a tvar -> 'a -> 'a
  (* Apply f to the current value, write back the second component, and return
     the first. Generalizes `swap`/`modifyTVar`. *)
  val stateTVar : 'a tvar -> ('a -> 'b * 'a) -> 'b

  val atomically : (unit -> 'a) -> 'a
  (* Run a transaction, returning `NONE` instead of propagating `Retry`
     (other exceptions still propagate after rollback). *)
  val atomicallyOpt : (unit -> 'a) -> 'a option
  (* Retry the transaction until it stops asking to `retry`, up to `limit`
     attempts. Each attempt is fully rolled back before the next. Returns
     `NONE` if every attempt retried; raises non-`Retry` exceptions. A fresh
     transaction with no external mutation always reaches the same decision,
     so `limit` mainly guards callers that mutate tvars between attempts. *)
  val runOrRetry : int -> (unit -> 'a) -> 'a option

  val orElse : (unit -> 'a) -> (unit -> 'a) -> 'a

  (* abort the current alternative and fall through to `orElse`'s second branch
     (rolling back this alternative's writes). Outside an `orElse`, propagates as
     `Retry`. *)
  val retry : unit -> 'a
  (* `check b` proceeds when b is true, otherwise calls `retry`. *)
  val check : bool -> unit

  (* Commit-time invariant: run the transaction, then assert `inv ()` over the
     committed state. If it fails, roll the whole transaction back and raise
     `Invariant`. NOTE: this validates ONCE at commit, not continuously as in a
     concurrent STM — there are no interleavings to revalidate against here. *)
  exception Invariant
  val always : (unit -> bool) -> (unit -> 'a) -> 'a
  (* `invariant pred tv body` is `always (fn () => pred (readTVar tv)) body`. *)
  val invariant : ('a -> bool) -> 'a tvar -> (unit -> 'b) -> 'b
end
