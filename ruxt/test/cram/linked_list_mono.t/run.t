Test RUXt in a monomorphised version of the standard library's LinkedList
  $ ruxt linked_list.rs --only-public --pass-fuel 1
  Compiling... done in <time>
  ruxt: internal error, uncaught exception:
        Failure("ptr_meta_as: expected len but got unit")
        
  [125]

  $ ruxt linked_list.rs --only-public --pass-fuel 2
  Compiling... done in <time>
  ruxt: internal error, uncaught exception:
        Failure("ptr_meta_as: expected len but got unit")
        
  [125]
