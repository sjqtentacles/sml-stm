structure Stm :> STM =
struct
  type 'a tvar = 'a ref
  exception Retry

  (* Undo log of the innermost active transaction (NONE when no transaction is
     running).  Each entry restores one tvar to the value it held before the
     transaction's first write to it.  Entries are pushed most-recent-first, so
     replaying them in order ends on the oldest snapshot = the original value.

     This is a SINGLE-THREADED STM: there is no concurrency here, but
     `atomically` gives genuine all-or-nothing semantics — if the body raises
     (including Retry) every write it performed is rolled back. There is no
     version/read-set validation because, with no other thread mutating tvars
     mid-transaction, it could never observe a conflict. *)
  val txLog : (unit -> unit) list ref option ref = ref NONE

  fun newTVar x = ref x
  fun readTVar tv = !tv
  fun writeTVar tv x =
    ( case !txLog of
          NONE => ()
        | SOME log => let val old = !tv in log := (fn () => tv := old) :: !log end
    ; tv := x )

  fun modifyTVar tv f = writeTVar tv (f (readTVar tv))

  fun modifyTVar' tv f =
    let val v = f (readTVar tv) in v; writeTVar tv v end

  fun swap tv x =
    let val old = readTVar tv in writeTVar tv x; old end

  fun stateTVar tv f =
    let val (b, a') = f (readTVar tv) in writeTVar tv a'; b end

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

  fun atomicallyOpt f =
    SOME (atomically f) handle Retry => NONE

  fun runOrRetry limit f =
    let
      fun loop n =
        if n <= 0 then NONE
        else case atomicallyOpt f of
                 SOME r => SOME r
               | NONE => loop (n - 1)
    in
      loop limit
    end

  (* Try f1 as its own transaction; if it asks to Retry, roll it back fully and
     run f2.  Because each alternative is wrapped in `atomically`, a partial
     write in f1 never leaks into f2. *)
  fun orElse f1 f2 =
    atomically f1 handle Retry => atomically f2

  (* `retry` aborts the current alternative; `atomically` rolls its writes back
     and `orElse` catches the `Retry` to run the fallback. *)
  fun retry () = raise Retry
  fun check b = if b then () else retry ()

  exception Invariant

  (* Validate `inv` at commit time. The body and the check run in one
     transaction, so a failed invariant rolls back the body's writes too. *)
  fun always inv body =
    atomically (fn () =>
      let val r = body ()
      in if inv () then r else raise Invariant end)

  fun invariant pred tv body =
    always (fn () => pred (readTVar tv)) body
end
