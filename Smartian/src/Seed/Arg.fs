namespace Smartian

open EVMAnalysis

/// Represents a single argument value, composed of Element array.
type Arg = {
  Spec : ArgSpec
  /// An array of elements.
  Elems : Element array
  /// Specifies the offset within an argument (i.e. the index of 'Elems'), which
  /// will be used for the next grey-box concolic testing.
  ElemCursor : int
}

module Arg =

  /// Initialize an argument. 'arrLen' is the number of elements to use for a
  /// dynamically sized 1-D array of addresses or integers, which is the only
  /// shape whose length is adjusted for a loop-store function. The length of a
  /// multi-dimensional array is left alone, since it is also used to split the
  /// packed bytes back into rows (see 'ArgData.relocArray').
  let init arrLen (argSpec: ArgSpec) =
    let elems =
      match argSpec.Kind with
      // Do not support dimension >= 4 for now.
      | Array (_, Array (_, Array (_, Array _))) -> failwith "Unsupported array"
      | Array (size1, Array (size2, Array (size3, elemTyp))) ->
        let len1 = SizeType.decideLen size1
        let len2 = SizeType.decideLen size2
        let len3 = SizeType.decideLen size3
        let len = len1 * len2 * len3
        Array.init len (fun _ -> Element.init elemTyp)
      // 2-dimensional arrays.
      | Array (size1, Array (size2, elemTyp)) ->
        let len = SizeType.decideLen size1 * SizeType.decideLen size2
        Array.init len (fun _ -> Element.init elemTyp)
      // 1-dimensional arrays of a dynamic size, holding addresses or integers.
      | Array (UnfixedSize, ((Address | UInt _ | Int _) as elemTyp)) ->
        Array.init arrLen (fun _ -> Element.init elemTyp)
      // 1-dimensional arrays.
      | Array (size, elemTyp) ->
        Array.init (SizeType.decideLen size) (fun _ -> Element.init elemTyp)
      // Singleton type.
      | t -> [| Element.init t |]
    { Spec = argSpec; Elems = elems; ElemCursor = 0 }

  /// Postprocess to ensure that the value is valid for a constructor argument.
  let fixForConstructor arg =
    let newElems =
      match arg.Spec.Kind with
      // 1-dimensional address arrays.
      | Array (size, Address) ->
        Array.replicate (SizeType.decideLen size) Element.DEPLOYER_ADDR
      // Singleton addres.
      | Address -> [| Element.DEPLOYER_ADDR |]
      | _ -> arg.Elems
    { arg with Elems = newElems }

  /// Return a deep-copied argument of a given argument.
  let copy arg =
    { arg with Arg.Elems = Array.map Element.copy arg.Elems }

  /// Concretize an argument into an array of 'byte array'.
  let concretize arg =
    { ArgSpec = arg.Spec; Bytes = Array.collect Element.concretize arg.Elems }

  /// Get the current element pointed by cursor.
  let getCurElem arg =
    arg.Elems.[arg.ElemCursor]

  /// Update (replace) the current element pointed by cursor.
  let setCurElem arg newElem =
    let newElems = Array.copy arg.Elems
    newElems.[arg.ElemCursor] <- newElem
    { arg with Elems = newElems }

  /// Set the element cursor position of the given argument.
  let setCursor arg newPos =
    { arg with ElemCursor = newPos}

  let rewindByteCursors arg =
    let mapper i elem =
      setCurElem (setCursor arg i) (Element.rewindByteCursor elem)
    Array.mapi mapper arg.Elems
