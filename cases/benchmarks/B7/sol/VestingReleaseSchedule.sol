pragma solidity ^0.4.25;

/**
 * VestingReleaseSchedule
 *
 * A team and investor vesting contract. Tranches are released by the operator
 * once an off-chain milestone is signed off, and the contract refuses to
 * release more than three tranches in one call, so the locked supply can only
 * be driven past zero by a long series of calls.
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

contract VestingReleaseSchedule {
    using SafeMath for uint256;

    struct Grant {
        uint256 total;
        uint256 released;
        uint256 startedAt;
        uint256 cliffDuration;
        bool revocable;
        bool revoked;
    }

    string public constant name = "Castellan Vesting";
    uint8 public constant decimals = 18;

    // 24,000,000 CSTL are locked for the team and early investors.
    uint256 public constant LOCKED_ALLOCATION = 24000000 * 10 ** 18;
    // Each milestone releases a 20,000 CSTL tranche.
    uint256 public constant TRANCHE_SIZE = 20000 * 10 ** 18;
    // Tranches released by a single call.
    uint8 public constant MAX_TRANCHES_PER_CALL = 3;
    uint256 public constant DEFAULT_CLIFF = 180 days;

    address public operator;
    address public treasury;
    uint256 public lockedSupply;
    uint256 public releasedSupply;
    uint256 public trancheCursor;
    uint256 public releaseCount;
    bool public scheduleLocked;

    address[] public beneficiaries;
    mapping(address => Grant) public grants;
    mapping(address => uint256) public vested;
    mapping(address => bool) public isBeneficiary;

    event GrantCreated(address indexed beneficiary, uint256 total, bool revocable);
    event GrantRevoked(address indexed beneficiary, uint256 unreleased);
    event TrancheReleased(address indexed beneficiary, uint256 amount, uint256 index);
    event ScheduleLocked(bool locked);
    event Withdrawn(address indexed beneficiary, uint256 amount);

    modifier onlyOperator() {
        require(msg.sender == operator, "caller is not the operator");
        _;
    }

    constructor() public {
        operator = msg.sender;
        treasury = msg.sender;
        lockedSupply = LOCKED_ALLOCATION;
        _createGrant(msg.sender, LOCKED_ALLOCATION, true);
    }

    function _createGrant(address beneficiary, uint256 total, bool revocable) internal {
        require(!isBeneficiary[beneficiary], "grant already exists");
        grants[beneficiary] = Grant({
            total: total,
            released: 0,
            startedAt: block.timestamp,
            cliffDuration: DEFAULT_CLIFF,
            revocable: revocable,
            revoked: false
        });
        beneficiaries.push(beneficiary);
        isBeneficiary[beneficiary] = true;
        emit GrantCreated(beneficiary, total, revocable);
    }

    function createGrant(address beneficiary, uint256 total, bool revocable) public onlyOperator {
        require(beneficiary != address(0), "zero address");
        require(total > 0, "total is zero");
        require(!scheduleLocked, "schedule is locked");
        _createGrant(beneficiary, total, revocable);
    }

    function revokeGrant(address beneficiary) public onlyOperator {
        Grant storage grant = grants[beneficiary];
        require(isBeneficiary[beneficiary], "no such grant");
        require(grant.revocable, "grant is not revocable");
        require(!grant.revoked, "already revoked");
        uint256 unreleased = grant.total.sub(grant.released);
        grant.revoked = true;
        emit GrantRevoked(beneficiary, unreleased);
    }

    function lockSchedule() public onlyOperator {
        scheduleLocked = true;
        emit ScheduleLocked(true);
    }

    /**
     * Release up to three tranches against the rotating beneficiary list. The
     * beneficiary ledger is credited with SafeMath, but the locked supply is
     * reduced by a bare subtraction, so the call that takes it past zero wraps
     * lockedSupply around to near 2**256 and lets the schedule keep running.
     */
    function releaseTranches(uint8 count) public onlyOperator returns (uint256) {
        require(count >= 1, "count is zero");
        require(count <= MAX_TRANCHES_PER_CALL, "count exceeds per-call limit");
        require(beneficiaries.length > 0, "no beneficiaries");
        for (uint8 i = 0; i < count; i++) {
            address beneficiary = beneficiaries[trancheCursor % beneficiaries.length];
            lockedSupply -= TRANCHE_SIZE;
            vested[beneficiary] = vested[beneficiary].add(TRANCHE_SIZE);
            grants[beneficiary].released = grants[beneficiary].released.add(TRANCHE_SIZE);
            releasedSupply = releasedSupply.add(TRANCHE_SIZE);
            trancheCursor++;
            emit TrancheReleased(beneficiary, TRANCHE_SIZE, releaseCount);
        }
        releaseCount++;
        return lockedSupply;
    }

    function releaseLinear(address beneficiary) public onlyOperator returns (uint256) {
        Grant storage grant = grants[beneficiary];
        require(isBeneficiary[beneficiary], "no such grant");
        require(!grant.revoked, "grant revoked");
        require(block.timestamp >= grant.startedAt + grant.cliffDuration, "cliff not reached");
        uint256 elapsed = block.timestamp - grant.startedAt;
        uint256 entitled = grant.total.mul(elapsed) / (4 * 365 days);
        if (entitled > grant.total) {
            entitled = grant.total;
        }
        require(entitled > grant.released, "nothing vested yet");
        uint256 amount = entitled.sub(grant.released);
        require(amount <= lockedSupply, "insufficient locked supply");
        lockedSupply = lockedSupply.sub(amount);
        grant.released = grant.released.add(amount);
        vested[beneficiary] = vested[beneficiary].add(amount);
        releasedSupply = releasedSupply.add(amount);
        emit TrancheReleased(beneficiary, amount, releaseCount);
        return amount;
    }

    function withdraw(uint256 amount) public returns (bool) {
        require(amount > 0, "amount is zero");
        require(amount <= vested[msg.sender], "amount exceeds vested");
        vested[msg.sender] = vested[msg.sender].sub(amount);
        emit Withdrawn(msg.sender, amount);
        return true;
    }

    function beneficiaryCount() public view returns (uint256) {
        return beneficiaries.length;
    }

    function tranchesRemaining() public view returns (uint256) {
        return lockedSupply / TRANCHE_SIZE;
    }

    function callsRemaining() public view returns (uint256) {
        return lockedSupply / (TRANCHE_SIZE * MAX_TRANCHES_PER_CALL);
    }

    function vestedOf(address beneficiary) public view returns (uint256) {
        return vested[beneficiary];
    }

    function grantTotal(address beneficiary) public view returns (uint256) {
        return grants[beneficiary].total;
    }

    function lockedBalance() public view returns (uint256) {
        return lockedSupply;
    }
}
