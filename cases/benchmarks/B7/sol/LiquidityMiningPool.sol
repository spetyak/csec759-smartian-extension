pragma solidity ^0.4.25;

/**
 * LiquidityMiningPool
 *
 * Emission schedule for a liquidity mining programme. Rewards are harvested
 * for a caller-supplied list of stakers with no cap on the list, and the
 * per-pool emission budget is held in a mapping keyed by pool id rather than
 * in a plain state variable.
 */

library SafeMath {
    function add(uint256 a, uint256 b) internal pure returns (uint256) {
        uint256 c = a + b;
        require(c >= a, "SafeMath: addition overflow");
        return c;
    }

    function sub(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b <= a, "SafeMath: subtraction underflow");
        return a - b;
    }

    function mul(uint256 a, uint256 b) internal pure returns (uint256) {
        if (a == 0) {
            return 0;
        }
        uint256 c = a * b;
        require(c / a == b, "SafeMath: multiplication overflow");
        return c;
    }

    function div(uint256 a, uint256 b) internal pure returns (uint256) {
        require(b > 0, "SafeMath: division by zero");
        return a / b;
    }
}

contract LiquidityMiningPool {
    using SafeMath for uint256;

    struct Pool {
        bytes32 pair;
        uint256 allocPoint;
        uint256 totalStaked;
        uint256 lastHarvest;
        bool open;
    }

    string public constant name = "Solstice Farm";
    uint8 public constant decimals = 18;

    // The genesis pool is funded with 400,000 SOL emissions.
    uint256 public constant GENESIS_EMISSION = 400000 * 10 ** 18;
    // Each harvested staker takes 500 SOL out of the pool.
    uint256 public constant REWARD_PER_STAKER = 500 * 10 ** 18;
    uint256 public constant GENESIS_POOL = 0;
    uint256 public constant MIN_STAKE = 10 * 10 ** 18;

    address public governance;
    uint256 public poolCount;
    uint256 public harvestCount;
    uint256 public totalEmitted;
    uint256 public totalValueLocked;
    bool public emergencyStop;

    Pool[] public pools;
    mapping(uint256 => uint256) public emissionBudget;
    mapping(uint256 => mapping(address => uint256)) public stakeOf;
    mapping(address => uint256) public pendingReward;
    mapping(address => uint256) public harvestedTotal;
    mapping(address => bool) public blocklist;

    event PoolAdded(uint256 indexed poolId, bytes32 pair, uint256 allocPoint);
    event Staked(uint256 indexed poolId, address indexed staker, uint256 amount);
    event Unstaked(uint256 indexed poolId, address indexed staker, uint256 amount);
    event Harvested(uint256 indexed poolId, address indexed staker, uint256 amount);
    event BudgetTopUp(uint256 indexed poolId, uint256 amount, uint256 newBudget);
    event EmergencyStop(bool stopped);

    modifier onlyGovernance() {
        require(msg.sender == governance, "caller is not governance");
        _;
    }

    modifier running() {
        require(!emergencyStop, "emergency stop engaged");
        _;
    }

    constructor() public {
        governance = msg.sender;
        pools.push(Pool({
            pair: "SOL-ETH",
            allocPoint: 1000,
            totalStaked: 0,
            lastHarvest: block.timestamp,
            open: true
        }));
        poolCount = 1;
        emissionBudget[GENESIS_POOL] = GENESIS_EMISSION;
    }

    function addPool(bytes32 pair, uint256 allocPoint, uint256 budget) public onlyGovernance {
        require(allocPoint > 0, "allocPoint is zero");
        pools.push(Pool({
            pair: pair,
            allocPoint: allocPoint,
            totalStaked: 0,
            lastHarvest: block.timestamp,
            open: true
        }));
        emissionBudget[poolCount] = budget;
        emit PoolAdded(poolCount, pair, allocPoint);
        poolCount++;
    }

    function stake(uint256 poolId, uint256 amount) public running {
        require(poolId < pools.length, "unknown pool");
        require(pools[poolId].open, "pool is closed");
        require(amount >= MIN_STAKE, "stake below minimum");
        require(!blocklist[msg.sender], "account is blocked");
        stakeOf[poolId][msg.sender] = stakeOf[poolId][msg.sender].add(amount);
        pools[poolId].totalStaked = pools[poolId].totalStaked.add(amount);
        totalValueLocked = totalValueLocked.add(amount);
        emit Staked(poolId, msg.sender, amount);
    }

    function unstake(uint256 poolId, uint256 amount) public running {
        require(poolId < pools.length, "unknown pool");
        require(amount <= stakeOf[poolId][msg.sender], "amount exceeds stake");
        stakeOf[poolId][msg.sender] = stakeOf[poolId][msg.sender].sub(amount);
        pools[poolId].totalStaked = pools[poolId].totalStaked.sub(amount);
        totalValueLocked = totalValueLocked.sub(amount);
        emit Unstaked(poolId, msg.sender, amount);
    }

    /**
     * Harvest the genesis pool for every staker in the list. The staker's
     * pending reward is credited with SafeMath, but the pool's emission budget
     * is debited with a bare subtraction, so the iteration after the budget
     * reaches zero wraps emissionBudget[GENESIS_POOL] around to near 2**256.
     */
    function harvestFor(address[] stakers) public onlyGovernance running returns (uint256) {
        require(stakers.length > 0, "empty batch");
        for (uint256 i = 0; i < stakers.length; i++) {
            address staker = stakers[i];
            emissionBudget[GENESIS_POOL] -= REWARD_PER_STAKER;
            pendingReward[staker] = pendingReward[staker].add(REWARD_PER_STAKER);
            totalEmitted = totalEmitted.add(REWARD_PER_STAKER);
            harvestCount++;
            emit Harvested(GENESIS_POOL, staker, REWARD_PER_STAKER);
        }
        pools[GENESIS_POOL].lastHarvest = block.timestamp;
        return emissionBudget[GENESIS_POOL];
    }

    function harvestOwn(uint256 poolId) public running returns (uint256) {
        require(poolId < pools.length, "unknown pool");
        require(stakeOf[poolId][msg.sender] > 0, "no stake");
        require(emissionBudget[poolId] >= REWARD_PER_STAKER, "budget exhausted");
        emissionBudget[poolId] = emissionBudget[poolId].sub(REWARD_PER_STAKER);
        pendingReward[msg.sender] = pendingReward[msg.sender].add(REWARD_PER_STAKER);
        totalEmitted = totalEmitted.add(REWARD_PER_STAKER);
        emit Harvested(poolId, msg.sender, REWARD_PER_STAKER);
        return pendingReward[msg.sender];
    }

    function claim() public returns (uint256) {
        uint256 amount = pendingReward[msg.sender];
        require(amount > 0, "nothing to claim");
        pendingReward[msg.sender] = 0;
        harvestedTotal[msg.sender] = harvestedTotal[msg.sender].add(amount);
        return amount;
    }

    function topUpBudget(uint256 poolId, uint256 amount) public onlyGovernance {
        require(poolId < pools.length, "unknown pool");
        require(amount > 0, "amount is zero");
        emissionBudget[poolId] = emissionBudget[poolId].add(amount);
        emit BudgetTopUp(poolId, amount, emissionBudget[poolId]);
    }

    function closePool(uint256 poolId) public onlyGovernance {
        require(poolId < pools.length, "unknown pool");
        pools[poolId].open = false;
    }

    function setBlocked(address account, bool state) public onlyGovernance {
        blocklist[account] = state;
    }

    function stop(bool state) public onlyGovernance {
        emergencyStop = state;
        emit EmergencyStop(state);
    }

    function harvestsRemaining() public view returns (uint256) {
        return emissionBudget[GENESIS_POOL] / REWARD_PER_STAKER;
    }

    function budgetOf(uint256 poolId) public view returns (uint256) {
        return emissionBudget[poolId];
    }

    function stakedBy(uint256 poolId, address staker) public view returns (uint256) {
        return stakeOf[poolId][staker];
    }

    function pendingOf(address staker) public view returns (uint256) {
        return pendingReward[staker];
    }
}
