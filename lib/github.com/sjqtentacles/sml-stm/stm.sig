(* stm.sig — software transactional memory. *)

signature STM =
sig
  type 'a tvar
  exception Retry

  val newTVar : 'a -> 'a tvar
  val readTVar : 'a tvar -> 'a
  val writeTVar : 'a tvar -> 'a -> unit
  val atomically : (unit -> 'a) -> 'a
  val orElse : (unit -> 'a) -> (unit -> 'a) -> 'a
  val transfer : int tvar * int tvar * int -> unit
end
