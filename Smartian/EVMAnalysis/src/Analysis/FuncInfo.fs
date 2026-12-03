namespace EVMAnalysis

open EVMAnalysis.Config
open EVMAnalysis.Domain.Taint
open EVMAnalysis.Domain.AbsVal

/// Information obtained as a result of an analysis.
type FuncInfo = {
  FuncSpec : FuncSpec
  // Variables tainted by the constructor. Read-only for non-constructor funcs.
  ConstrTainted : Set<Variable>
  // Variables defined (i.e. SSTORE) by this function.
  Defs : Set<Variable>
  // Variables used (i.e. SLOAD) by this function.
  Uses : Set<Variable>
  // Number of SStore executions seen so far (counted per occurrence, unlike Defs).
  SStoreCount : int
  // Constants stored into a map or an array entry (e.g. 'balances[x] = C'). Only
  // collected for the constructor, where such a store is an initialization.
  AggrConsts : Set<bigint>
  // Constants store into a plain state variable (e.g. '_totalSupply = C'). Only
  // collected for the constructor.
  SingletonConsts : Set<bigint>
  // Constants combined with a value loaded from storage by an arithmetic
  // operation (e.g. the 2000 * 10 ** 8 of 'balances[x] -= 2000 * 10 ** 8').
  // Each one is a candidate for the per-iteration delta of a loop.
  ArithConsts : Set<bigint>
}

module FuncInfo =

  /// Is a variable a map or an array entry, rather than a plain state variable?
  let private isAggrVar = function
    | MapVar _ | ArrayVar _ -> true
    | Singleton _ -> false

  let init func constrTainted =
    { FuncSpec = func
      ConstrTainted = constrTainted
      Defs = Set.empty
      Uses = Set.empty 
      SStoreCount = 0 
      AggrConsts = Set.empty
      SingletonConsts = Set.empty
      ArithConsts = Set.empty }

  let print funcInfo =
    let name = FuncSpec.getName funcInfo.FuncSpec
    let ownerStr = if funcInfo.FuncSpec.OnlyOwner then " (onlyOwner)" else ""
    let loopStr = if funcInfo.FuncSpec.HasLoopStore then " (loopStore)" else ""
    let defStr = Set.map Variable.toString funcInfo.Defs |> String.concat ", "
    let useStr = Set.map Variable.toString funcInfo.Uses |> String.concat ", "
    printfn "%s:%s%s Def = { %s }, Use = { %s }" name ownerStr loopStr defStr useStr
    if not (Set.isEmpty funcInfo.AggrConsts) then
      printfn "  Constants stored into state variables: %A"
        funcInfo.SingletonConsts
    if not (Set.isEmpty funcInfo.ArithConsts) then
      printfn "  Constants applied to storage values: %A" funcInfo.ArithConsts

  let addCheckSender funcInfo =
    let newFuncSpec = { funcInfo.FuncSpec with OnlyOwner = true }
    { funcInfo with FuncSpec = newFuncSpec }

  let addSStore k v funcInfo =
    let vars = AbsVal.toVariables k
    let isConstr = (funcInfo.FuncSpec.Kind = Constructor)
    let isCallerTainted = AbsVal.hasTaint Taint.Caller v
    let isArgTainted = AbsVal.hasTaint Taint.ConstrArg v
    let constrTainted = if isConstr && (isCallerTainted || isArgTainted)
                        then Set.union vars funcInfo.ConstrTainted
                        else funcInfo.ConstrTainted
    let defs = Set.union vars funcInfo.Defs
    // Remember a constant written during the construction, which is a candidate
    // for the initial value that a loop has to exhaust. Note that the key of a
    // map entry is not modeled, so this tells us that *some* account starts with
    // this balance, not which one.
    let constOpt = if isConstr then AbsVal.tryGetConst v else None
    let aggrConsts, singletonConsts =
      match constOpt with
      | Some c when c > 0I && Set.exists isAggrVar vars ->
        (Set.add c funcInfo.AggrConsts, funcInfo.SingletonConsts)
      | Some c when c > 0I ->
        (funcInfo.AggrConsts, Set.add c funcInfo.SingletonConsts)
      | Some _ | None -> (funcInfo.AggrConsts, funcInfo.SingletonConsts)
    { funcInfo with ConstrTainted = constrTainted
                    Defs = defs 
                    SStoreCount = funcInfo.SStoreCount + 1 
                    AggrConsts = aggrConsts
                    SingletonConsts = singletonConsts }

  /// Mark that this function updates a state variable inside a loop.
  let addLoopStore funcInfo =
    let newFuncSpec = { funcInfo.FuncSpec with HasLoopStore = true }
    { funcInfo with FuncSpec = newFuncSpec }

  let addSLoad k funcInfo =
    let uses = Set.union funcInfo.Uses (AbsVal.toVariables k)
    { funcInfo with Uses = uses }

  /// Record a constant that an arithmetic operation applies to a value loaded
  /// from storage.
  let addArithConst c funcInfo =
    { funcInfo with ArithConsts = Set.add c funcInfo.ArithConsts }

  /// Pick the constant that is most likely to be the initial balance of an
  /// account, out of the constants that the constructor stored. A constant
  /// written to a map or an array entry ('balance[x] = C') is preffered. If
  /// there is none, which happens when the value is copied from another state
  /// variable, fall back to the constants written to plain state variables,
  /// restricted to a range that a balance can plausibly fall in.
  let pickInitConst constrInfo =
    if not (Set.isEmpty constrInfo.AggrConsts)
    then Some (Set.maxElement constrInfo.AggrConsts)
    else
      let isPlausible c = c >= MIN_INIT_BALANCE && c <= MAX_INIT_BALANCE
      let consts = Set.filter isPlausible constrInfo.SingletonConsts
      if Set.isEmpty consts then None else Some (Set.maxElement consts)

  /// Estimate how many loop iterations are needed to exhaust the initial value
  /// 'initConstOpt', and record it in the spec of a function that stores into a
  /// state variable inside a loop. The largest per-iteration constant is used,
  /// since a small one is more likely to be an offset or a counter that the
  /// taint filter failed to exclude.
  let estimateLoopDepth initConstOpt funcInfo =
    if not funcInfo.FuncSpec.HasLoopStore then funcInfo
    else
      let name = FuncSpec.getName funcInfo.FuncSpec
      let deltaOpt = if Set.isEmpty funcInfo.ArithConsts then None
                     else Some (Set.maxElement funcInfo.ArithConsts)
      match initConstOpt, deltaOpt with
      | Some initConst, Some delta when initConst >= delta ->
        let bound = bigint MAX_LOOP_ITERATIONS
        let iterations = int (min (initConst / delta + 1I) bound)
        let capStr = if iterations = MAX_LOOP_ITERATIONS then " (capped)" else ""
        printfn "[LoopDepth] %s: initial = %A, delta = %A, %d iterations%s"
          name initConst delta iterations capStr
        let newFuncSpec = { funcInfo.FuncSpec with LoopIterations = iterations }
        { funcInfo with FuncSpec = newFuncSpec }
      | _ ->
        printfn "[LoopDepth] %s: no estimate (initial = %A, delta = %A)"
          name initConstOpt deltaOpt
        funcInfo
