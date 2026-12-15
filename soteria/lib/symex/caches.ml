(** The global caches of pure functions, which can be emptied to free memory
    without changing any result *)

let clearers : (unit -> unit) list ref = ref []

(** Registers [clear] as a way of emptying a cache *)
let register clear = clearers := clear :: !clearers

(** Empties every registered cache *)
let clear () = List.iter (fun clear -> clear ()) !clearers
