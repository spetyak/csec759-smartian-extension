namespace EVMAnalysis

open EVMAnalysis.Config

type SizeType =
  | FixedSize of int
  | UnfixedSize

module SizeType =

  let parse sizeStr =
    if sizeStr = "" then UnfixedSize else FixedSize (int sizeStr)

  let decideLen = function
    | FixedSize n -> n
    | UnfixedSize -> UNFIXED_ARRAY_INIT_LEN

/// Represents the type as a compile-time fixed size or a dynamic size.
type ArgType =
  | Int of ByteWidth: int
  | UInt of ByteWidth : int
  | Address
  | Bool
  | Byte
  | String
  | Array of (SizeType * ArgType)

type ArgSpec = {
  /// Original string that specifies type. Needed for ABI encoding interface.
  TypeStr : string
  /// Represents the type of element.
  Kind : ArgType
}

module ArgSpec =
  let UInt256 = { TypeStr = "uint256"; Kind = ArgType.UInt 32 }

type FuncKind =
  | Constructor
  | Fallback
  | Normal

module FuncKind =

  let ofString = function
    | "constructor" -> Constructor
    | "fallback" -> Fallback
    | "function" -> Normal
    | _ -> failwith "Invalid function kind string"

type FuncSpec = {
  Name: string
  Signature: byte array
  Kind: FuncKind
  Payable: bool
  OnlyOwner: bool
  // True if the function updates a state variable (SSTORE) inside a loop.
  HasLoopStore: bool
  // Number of loop iterations estimated to be needed to make an arithmetic
  // operation in the loop overflow or underflow. Zero if unknown.
  LoopIterations: int
  Entry: uint64
  ArgSpecs: ArgSpec array
}

module FuncSpec =

  // Note that we handle TX ether value as an argument, as well.

  let initConstructor payable args =
    { Name = "constructor"
      Signature = [| |]
      Kind = Constructor
      Payable = payable
      OnlyOwner = false
      HasLoopStore = false
      LoopIterations = 0
      Entry = 0UL
      ArgSpecs = Array.append [| ArgSpec.UInt256 |] args }

  let DEFAULT_CONSTURCTOR = initConstructor false [| |]

  let initFallback payable =
    { Name = "fallback"
      Signature = [| |]
      Kind = Fallback
      Payable = payable
      OnlyOwner = false
      HasLoopStore = false
      LoopIterations = 0
      Entry = 0UL
      ArgSpecs = [| ArgSpec.UInt256 |] }

  let DEFAULT_FALLBACK = initFallback false

  let init name sign kind payable entry args =
    { Name = name
      Signature = sign
      Kind = kind
      Payable = payable
      OnlyOwner = false
      HasLoopStore = false
      LoopIterations = 0
      Entry = entry
      ArgSpecs = Array.append [| ArgSpec.UInt256 |] args }

  let initDummy sign kind entry =
    { Name = ""
      Signature = sign
      Kind = kind
      Payable = false
      OnlyOwner = false
      HasLoopStore = false
      LoopIterations = 0
      Entry = entry
      ArgSpecs = [| ArgSpec.UInt256; ArgSpec.UInt256 |] }

  let getName func =
    let signStr = Array.map (sprintf "%02x") func.Signature |> String.concat ""
    if func.Name <> "" && signStr = "" then sprintf "%s" func.Name
    elif func.Name <> "" then sprintf "%s(%s)" func.Name signStr
    else signStr

  /// Decide how to cover the loop of a function that stores into a state
  /// variable inside a loop: the number of elements to put in each of its
  /// dynamically sized 1-D array arguments, and the number of times to call it
  /// within a transaction sequence. A function with no such loop, or one whose
  /// estimate was discarded, keeps the original behavior of SMARTIAN.
  let decideLoopPlan (func: FuncSpec) =
    if not func.HasLoopStore then (UNFIXED_ARRAY_INIT_LEN, 1)
    elif func.LoopIterations <= 0
    then (UNFIXED_ARRAY_INIT_LEN, FALLBACK_LOOP_REPEATS)
    else
      let iterations = min func.LoopIterations MAX_LOOP_ITERATIONS
      let arrLen = max UNFIXED_ARRAY_INIT_LEN
                       (min iterations MAX_UNFIXED_ARRAY_LEN)
      let repeats = (iterations + arrLen - 1) / arrLen // Round up.
      (arrLen, max 1 (min repeats MAX_LOOP_REPEATS))

type ContractSpec = {
  Constructor : FuncSpec
  NormalFunctions : FuncSpec array
}

module ContractSpec =

  let make constructor normalFuncs =
    { Constructor = constructor; NormalFunctions = normalFuncs }
