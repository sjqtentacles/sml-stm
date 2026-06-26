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
  (* set a new value and return the old one *)
  val swap : 'a tvar -> 'a -> 'a

  val atomically : (unit -> 'a) -> 'a
  val orElse : (unit -> 'a) -> (unit -> 'a) -> 'a

  (* abort the current alternative and fall through to `orElse`'s second branch
     (rolling back this alternative's writes). Outside an `orElse`, propagates as
     `Retry`. *)
  val retry : unit -> 'a
  (* `check b` proceeds when b is true, otherwise calls `retry`. *)
  val check : bool -> unit

  val transfer : int tvar * int tvar * int -> unit
end
