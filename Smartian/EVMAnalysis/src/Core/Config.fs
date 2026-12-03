module EVMAnalysis.Config

let UNFIXED_ARRAY_INIT_LEN = 4

/// Maximum number of elements to use for a dynamically sized 1-D array, when
/// the static analysis asks for a deeper loop. A loop iteration that updates two
/// map entries and emits an event costs well below 50,000 gas, so 128 of them
/// stay within TX_GASLIMIT (10,000,000) with a wide margin.
let MAX_UNFIXED_ARRAY_LEN = 128

/// Maximum number of times a single loop-store function is repeated within a
/// transaction sequence.
let MAX_LOOP_REPEATS = 128

/// Upper bound of the estimated iteration count, i.e. the deepest loop that the
/// two bounds above can cover.
let MAX_LOOP_ITERATIONS = MAX_UNFIXED_ARRAY_LEN * MAX_LOOP_REPEATS

/// Number of repetitions to use for a function that stores into a state
/// variable inside a loop, when the needed depth could not be estimated.
let FALLBACK_LOOP_REPEATS = 10

/// Range of a constant that is accepted as the initial balance of an account
/// when it is taken from a plain state variable instead of a map entry. The
/// lower bound drops flags and decimals, and the upper bound drops short string
/// literals, which Solidity packs into a single storage word.
let MIN_INIT_BALANCE = 1000I
let MAX_INIT_BALANCE = System.Numerics.BigInteger.Pow(2I, 128)

