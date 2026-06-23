structure Tests =
struct
  open Harness
  structure S = Stm
  fun run () =
  let
    val a = S.newTVar 100
    val b = S.newTVar 50
    val () = section "atomic transfer invariant"
    val () = (S.transfer (a, b, 30); ())
    val () = checkInt "from balance" (70, S.readTVar a)
    val () = checkInt "to balance" (80, S.readTVar b)
    val () = checkInt "total preserved" (150, S.readTVar a + S.readTVar b)
    val () = checkRaises "insufficient funds retries" (fn () => S.transfer (a, b, 1000))

    (* The failed transfer above must have rolled back: balances unchanged. *)
    val () = section "rollback on Retry leaves state untouched"
    val () = checkInt "from still 70 after failed transfer" (70, S.readTVar a)
    val () = checkInt "to still 80 after failed transfer" (80, S.readTVar b)

    (* A transaction that writes and THEN raises must undo the write. This is
       the property the old `atomically f = f ()` implementation did NOT have. *)
    val () = section "writes before an exception are undone"
    val x = S.newTVar 1
    val () = checkRaises "tx aborts after writing"
               (fn () => S.atomically (fn () =>
                  (S.writeTVar x 999; raise S.Retry)))
    val () = checkInt "x rolled back to 1" (1, S.readTVar x)

    val () = section "successful transaction commits"
    val () = (S.atomically (fn () => (S.writeTVar x 7; S.writeTVar x 8)); ())
    val () = checkInt "x committed as 8" (8, S.readTVar x)

    val () = section "orElse falls through without leaking f1's writes"
    val y = S.newTVar 0
    val r = S.orElse
              (fn () => (S.writeTVar y 42; raise S.Retry))   (* aborts *)
              (fn () => (S.writeTVar y 5; S.readTVar y))      (* taken *)
    val () = checkInt "orElse returns f2 result" (5, r)
    val () = checkInt "y reflects f2 only (f1 rolled back)" (5, S.readTVar y)

    val () = section "nested transaction rolls back with outer"
    val z = S.newTVar 0
    val () = checkRaises "outer aborts after inner commit"
               (fn () => S.atomically (fn () =>
                  ( S.atomically (fn () => S.writeTVar z 11)   (* inner commits *)
                  ; raise S.Retry )))                          (* outer aborts  *)
    val () = checkInt "inner write undone by outer rollback" (0, S.readTVar z)
  in Harness.run () end
end
