pragma solidity ^0.4.25;

/**
 * StakingRewardPool
 *
 * A proof-of-stake reward distributor. Each call to distributeEpochRewards
 * settles a fixed batch of validators from a rotating cursor, so the number of
 * loop iterations per call is bounded by the contract itself and cannot be
 * influenced by the caller. Draining the pool therefore takes a long run of
 * calls rather than one large one.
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
}

contract StakingRewardPool {
    using SafeMath for uint256;

    struct Validator {
        address account;
        uint256 stake;
        uint256 joinedAt;
        bool active;
    }

    string public constant name = "Helios Staking Pool";
    uint8 public constant decimals = 18;

    // 250,000 HLS are reserved for validator rewards at deployment.
    uint256 public constant INITIAL_REWARD_POOL = 250000 * 10 ** 18;
    // Every settled validator slot is paid a flat 500 HLS per epoch.
    uint256 public constant REWARD_PER_VALIDATOR = 500 * 10 ** 18;
    // Validators settled by a single call to distributeEpochRewards.
    uint256 public constant SETTLEMENT_BATCH = 4;
    uint256 public constant MIN_STAKE = 32 * 10 ** 18;

    address public operator;
    uint256 public rewardPool;
    uint256 public cursor;
    uint256 public epoch;
    uint256 public totalStaked;
    bool public distributionHalted;

    Validator[] public validators;
    mapping(address => uint256) public validatorIndex;
    mapping(address => uint256) public accruedRewards;
    mapping(address => uint256) public withdrawnRewards;
    mapping(address => bool) public isValidator;

    event ValidatorRegistered(address indexed account, uint256 stake);
    event ValidatorExited(address indexed account, uint256 stake);
    event RewardsSettled(address indexed account, uint256 amount, uint256 epoch);
    event RewardsClaimed(address indexed account, uint256 amount);
    event PoolToppedUp(uint256 amount, uint256 newBalance);
    event DistributionHalted(bool halted);

    modifier onlyOperator() {
        require(msg.sender == operator, "caller is not the operator");
        _;
    }

    constructor() public {
        operator = msg.sender;
        rewardPool = INITIAL_REWARD_POOL;
        _registerValidator(msg.sender, MIN_STAKE);
    }

    function _registerValidator(address account, uint256 stakeAmount) internal {
        require(!isValidator[account], "validator already registered");
        validatorIndex[account] = validators.length;
        validators.push(Validator({
            account: account,
            stake: stakeAmount,
            joinedAt: block.timestamp,
            active: true
        }));
        isValidator[account] = true;
        totalStaked = totalStaked.add(stakeAmount);
        emit ValidatorRegistered(account, stakeAmount);
    }

    function registerValidator(address account, uint256 stakeAmount) public onlyOperator {
        require(account != address(0), "zero address");
        require(stakeAmount >= MIN_STAKE, "stake below minimum");
        _registerValidator(account, stakeAmount);
    }

    function exitValidator(address account) public onlyOperator {
        require(isValidator[account], "not a validator");
        uint256 idx = validatorIndex[account];
        require(validators[idx].active, "validator already exited");
        validators[idx].active = false;
        totalStaked = totalStaked.sub(validators[idx].stake);
        isValidator[account] = false;
        emit ValidatorExited(account, validators[idx].stake);
    }

    function topUpPool(uint256 amount) public onlyOperator {
        require(amount > 0, "amount is zero");
        rewardPool = rewardPool.add(amount);
        emit PoolToppedUp(amount, rewardPool);
    }

    function haltDistribution(bool halted) public onlyOperator {
        distributionHalted = halted;
        emit DistributionHalted(halted);
    }

    /**
     * Settle one batch of validator slots. The credited side is guarded by
     * SafeMath, but the pool is debited with a bare subtraction, so the call
     * that follows the one draining the pool wraps rewardPool around to near
     * 2**256 and keeps paying out.
     */
    function distributeEpochRewards() public onlyOperator returns (uint256) {
        require(!distributionHalted, "distribution is halted");
        require(validators.length > 0, "no validators");
        for (uint256 i = 0; i < SETTLEMENT_BATCH; i++) {
            uint256 slot = cursor % validators.length;
            address account = validators[slot].account;
            rewardPool -= REWARD_PER_VALIDATOR;
            accruedRewards[account] = accruedRewards[account].add(REWARD_PER_VALIDATOR);
            cursor++;
            emit RewardsSettled(account, REWARD_PER_VALIDATOR, epoch);
        }
        epoch++;
        return rewardPool;
    }

    function claimRewards() public returns (uint256) {
        uint256 amount = accruedRewards[msg.sender];
        require(amount > 0, "nothing to claim");
        accruedRewards[msg.sender] = 0;
        withdrawnRewards[msg.sender] = withdrawnRewards[msg.sender].add(amount);
        emit RewardsClaimed(msg.sender, amount);
        return amount;
    }

    function validatorCount() public view returns (uint256) {
        return validators.length;
    }

    function activeValidatorCount() public view returns (uint256) {
        uint256 count = 0;
        for (uint256 i = 0; i < validators.length; i++) {
            if (validators[i].active) {
                count++;
            }
        }
        return count;
    }

    function epochsRemaining() public view returns (uint256) {
        return rewardPool / (REWARD_PER_VALIDATOR * SETTLEMENT_BATCH);
    }

    function stakeOf(address account) public view returns (uint256) {
        if (!isValidator[account]) {
            return 0;
        }
        return validators[validatorIndex[account]].stake;
    }

    function pendingOf(address account) public view returns (uint256) {
        return accruedRewards[account];
    }

    function poolBalance() public view returns (uint256) {
        return rewardPool;
    }
}
