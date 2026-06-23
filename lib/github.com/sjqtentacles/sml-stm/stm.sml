structure Stm :> STM =
struct
  type 'a tvar = 'a ref
  exception Retry

  (* Undo log of the innermost active transaction (NONE when no transaction is
     running).  Each entry restores one tvar to the value it held before the
     transaction's first write to it.  Entries are pushed most-recent-first, so
     replaying them in order ends on the oldest snapshot = the original value.

     This is a single-threaded, optimistic STM: there is no concurrency here,
     but `atomically` gives genuine all-or-nothing semantics — if the body
     raises (including Retry) every write it performed is rolled back. *)
  val txLog : (unit -> unit) list ref option ref = ref NONE

  fun newTVar x = ref x
  fun readTVar tv = !tv
  fun writeTVar tv x =
    ( case !txLog of
          NONE => ()
        | SOME log => let val old = !tv in log := (fn () => tv := old) :: !log end
    ; tv := x )

  fun atomically f =
    let
      val outer = !txLog
      val log = ref []
      val () = txLog := SOME log
    in
      (let val r = f ()
       in
         (* commit: hand our undo entries to the enclosing transaction (if any)
            so an outer rollback also reverts them, then restore context *)
         (case outer of SOME ol => ol := !log @ !ol | NONE => ());
         txLog := outer;
         r
       end)
      handle e =>
        ( List.app (fn u => u ()) (!log)   (* roll back this transaction *)
        ; txLog := outer
        ; raise e )
    end

  (* Try f1 as its own transaction; if it asks to Retry, roll it back fully and
     run f2.  Because each alternative is wrapped in `atomically`, a partial
     write in f1 never leaks into f2. *)
  fun orElse f1 f2 =
    atomically f1 handle Retry => atomically f2

  fun transfer (from, to, amt) =
    atomically (fn () =>
      let val bal = readTVar from
      in if bal < amt then raise Retry
         else (writeTVar from (bal - amt); writeTVar to (readTVar to + amt)) end)
end
