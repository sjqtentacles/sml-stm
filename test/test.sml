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

    val () = section "modifyTVar and swap"
    val m = S.newTVar 10
    val () = (S.atomically (fn () => S.modifyTVar m (fn n => n + 5)); ())
    val () = checkInt "modifyTVar applies function" (15, S.readTVar m)
    val old = S.atomically (fn () => S.swap m 99)
    val () = checkInt "swap returns old value" (15, old)
    val () = checkInt "swap installs new value" (99, S.readTVar m)
    val () = checkRaises "modifyTVar rolls back on later exception"
               (fn () => S.atomically (fn () =>
                  (S.modifyTVar m (fn _ => 1); raise S.Retry)))
    val () = checkInt "m unchanged after rolled-back modify" (99, S.readTVar m)

    val () = section "check / retry drive orElse"
    val flag = S.newTVar false
    val w = S.newTVar 0
    val r2 = S.orElse
               (fn () => (S.writeTVar w 1; S.check (S.readTVar flag); 100))  (* check false -> retry *)
               (fn () => (S.writeTVar w 2; 200))                            (* fallback *)
    val () = checkInt "orElse takes fallback when check false" (200, r2)
    val () = checkInt "w reflects fallback only" (2, S.readTVar w)
    val () = (S.writeTVar flag true; ())
    val r3 = S.orElse
               (fn () => (S.check (S.readTVar flag); 100))   (* check true -> proceed *)
               (fn () => 200)
    val () = checkInt "orElse takes first branch when check true" (100, r3)
    val () = checkRaises "bare retry outside orElse propagates"
               (fn () => S.atomically (fn () => S.retry ()))

    val () = section "any exception (not just Retry) rolls back all writes"
    val p = S.newTVar 1
    val q = S.newTVar 2
    val () = checkRaises "tx raising Fail rolls back"
               (fn () => S.atomically (fn () =>
                  (S.writeTVar p 10; S.writeTVar q 20; raise Fail "boom")))
    val () = checkInt "p restored after Fail" (1, S.readTVar p)
    val () = checkInt "q restored after Fail" (2, S.readTVar q)

    val () = section "nested: inner failure does not abort outer"
    val k = S.newTVar 0
    val () = (S.atomically (fn () =>
                ( (S.atomically (fn () => (S.writeTVar k 5; raise S.Retry))
                     handle S.Retry => ())   (* inner aborts, caught here *)
                ; S.writeTVar k 7 )); ())     (* outer commits k := 7 *)
    val () = checkInt "outer commit after inner abort" (7, S.readTVar k)
  in Harness.run () end
end
