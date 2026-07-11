(* demo.sml - single-threaded STM: a transactional counter and log tvar,
   swap and stateTVar, an orElse/retry fallback, and a commit-time invariant.
   Deterministic: sequential execution only, no real concurrency. *)

val counter = Stm.newTVar 0
val log = Stm.newTVar ([] : string list)

val () = print "Transaction 1: increment counter, append to log\n"
val () =
  Stm.atomically (fn () =>
    ( Stm.modifyTVar  counter (fn n => n + 1)
    ; Stm.modifyTVar' log (fn xs => xs @ ["incremented"]) ))
val () = print ("  counter = " ^ Int.toString (Stm.readTVar counter) ^ "\n")
val () = print ("  log     = [" ^ String.concatWith ", " (Stm.readTVar log) ^ "]\n")

val old = Stm.swap counter 100
val () = print ("\nswap counter to 100, old value was " ^ Int.toString old ^ "\n")

val popped = Stm.atomically (fn () => Stm.stateTVar counter (fn n => (n, n - 1)))
val () = print ("stateTVar: returned " ^ Int.toString popped
                ^ ", counter now " ^ Int.toString (Stm.readTVar counter) ^ "\n")

val branch =
  Stm.orElse
    (fn () => (Stm.check (Stm.readTVar counter > 1000); "first branch"))
    (fn () => "fallback branch")
val () = print ("\norElse: took the " ^ branch ^ "\n")

val () =
  Stm.invariant (fn n => n >= 0) counter (fn () =>
    Stm.modifyTVar counter (fn n => n + 5))
val () = print ("\ninvariant (counter >= 0) held; counter = "
                ^ Int.toString (Stm.readTVar counter) ^ "\n")
