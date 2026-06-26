structure Tests =
struct
  open Harness
  structure S = Stm

  (* Inlined transfer (transfer was removed from the public API): move `amt`
     from `from` to `to` atomically, retrying if there are insufficient funds. *)
  fun transfer (from, to, amt) =
    S.atomically (fn () =>
      let val bal = S.readTVar from
      in if bal < amt then raise S.Retry
         else (S.writeTVar from (bal - amt); S.writeTVar to (S.readTVar to + amt)) end)

  fun run () =
  let
    val a = S.newTVar 100
    val b = S.newTVar 50
    val () = section "atomic transfer invariant"
    val () = (transfer (a, b, 30); ())
    val () = checkInt "from balance" (70, S.readTVar a)
    val () = checkInt "to balance" (80, S.readTVar b)
    val () = checkInt "total preserved" (150, S.readTVar a + S.readTVar b)
    val () = checkRaises "insufficient funds retries" (fn () => transfer (a, b, 1000))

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

    val () = section "stateTVar and modifyTVar'"
    val s = S.newTVar 10
    val popped = S.atomically (fn () => S.stateTVar s (fn n => (n, n + 1)))
    val () = checkInt "stateTVar returns first component" (10, popped)
    val () = checkInt "stateTVar writes second component" (11, S.readTVar s)
    val () = (S.atomically (fn () => S.modifyTVar' s (fn n => n * 2)); ())
    val () = checkInt "modifyTVar' applies" (22, S.readTVar s)
    val () = checkRaises "modifyTVar' rolls back on later exception"
               (fn () => S.atomically (fn () =>
                  (S.modifyTVar' s (fn _ => 0); raise S.Retry)))
    val () = checkInt "s unchanged after rolled-back modify'" (22, S.readTVar s)

    val () = section "atomicallyOpt"
    val () = checkBool "SOME on success"
               (true, S.atomicallyOpt (fn () => S.readTVar s) = SOME 22)
    val () = checkBool "NONE on retry"
               (true, S.atomicallyOpt (fn () => (S.writeTVar s 999; S.retry ())) = NONE)
    val () = checkInt "atomicallyOpt rolled back the write" (22, S.readTVar s)
    val () = checkRaises "atomicallyOpt propagates non-Retry"
               (fn () => S.atomicallyOpt (fn () => raise Fail "x"))

    val () = section "runOrRetry"
    val gate = S.newTVar false
    val () = checkBool "exhausts attempts when always retrying"
               (true, S.runOrRetry 3 (fn () => (S.check (S.readTVar gate); 1)) = NONE)
    val () = (S.writeTVar gate true; ())
    val () = checkBool "succeeds once condition holds"
               (true, S.runOrRetry 3 (fn () => (S.check (S.readTVar gate); 42)) = SOME 42)

    val () = section "invariant combinators"
    val acct = S.newTVar 100
    (* a withdrawal that keeps the balance non-negative commits *)
    val ok = S.invariant (fn n => n >= 0) acct (fn () => (S.modifyTVar acct (fn n => n - 40); "done"))
    val () = checkString "invariant holds -> commits" ("done", ok)
    val () = checkInt "balance updated" (60, S.readTVar acct)
    (* one that would overdraw is rejected and rolled back *)
    val () = checkRaises "invariant violated raises Invariant"
               (fn () => S.invariant (fn n => n >= 0) acct
                           (fn () => S.modifyTVar acct (fn n => n - 100)))
    val () = checkInt "balance rolled back after violation" (60, S.readTVar acct)
    val () = checkBool "always passes through result"
               (true, S.always (fn () => true) (fn () => 7) = 7)
  in Harness.run () end
end
