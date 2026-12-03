pragma solidity ^0.4.25;

/**
 * LoyaltyPointsLedger
 *
 * A retail loyalty programme. Two separate accounting paths can be driven past
 * zero:
 *   - redeemBatch, where the caller supplies the member list and the number of
 *     iterations per call is unbounded;
 *   - applyMonthlyDecay, where the contract settles a fixed three partners per
 *     call, so the promotional reserve can only be drained over many calls.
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

contract LoyaltyPointsLedger {
    using SafeMath for uint256;

    struct Member {
        uint256 balance;
        uint256 lifetimeEarned;
        uint256 lifetimeRedeemed;
        uint8 tier;
        bool enrolled;
    }

    string public constant programName = "Bluebird Rewards";

    // 3,000,000 points are issued to the redemption vault at launch.
    uint256 public constant VAULT_ALLOCATION = 3000000;
    // A single redemption is worth 2,000 points.
    uint256 public constant REDEMPTION_COST = 2000;
    // 90,000 points back the partner promotion reserve.
    uint256 public constant PROMO_RESERVE = 90000;
    // Each partner settled by the decay sweep costs 500 points.
    uint256 public constant DECAY_CREDIT = 500;
    // Partners settled by one call to applyMonthlyDecay.
    uint256 public constant DECAY_BATCH = 3;

    address public administrator;
    uint256 public pointsVault;
    uint256 public promoReserve;
    uint256 public decayCursor;
    uint256 public sweepCount;
    uint256 public redemptionCount;
    uint256 public enrolledMembers;
    bool public programSuspended;

    address[] public partners;
    mapping(address => Member) public members;
    mapping(address => uint256) public partnerCredits;
    mapping(address => bool) public isPartner;
    mapping(uint8 => uint256) public tierMultiplier;

    event Enrolled(address indexed member, uint8 tier);
    event PointsEarned(address indexed member, uint256 amount);
    event PointsRedeemed(address indexed member, uint256 amount);
    event PartnerAdded(address indexed partner);
    event DecayApplied(address indexed partner, uint256 amount, uint256 sweep);
    event ProgramSuspended(bool suspended);

    modifier onlyAdmin() {
        require(msg.sender == administrator, "caller is not the administrator");
        _;
    }

    modifier active() {
        require(!programSuspended, "program is suspended");
        _;
    }

    constructor() public {
        administrator = msg.sender;
        pointsVault = VAULT_ALLOCATION;
        promoReserve = PROMO_RESERVE;
        tierMultiplier[0] = 100;
        tierMultiplier[1] = 125;
        tierMultiplier[2] = 150;
        tierMultiplier[3] = 200;
        partners.push(msg.sender);
        isPartner[msg.sender] = true;
    }

    function enroll(address member, uint8 tier) public onlyAdmin {
        require(member != address(0), "zero address");
        require(tier <= 3, "unknown tier");
        require(!members[member].enrolled, "already enrolled");
        members[member] = Member({
            balance: 0,
            lifetimeEarned: 0,
            lifetimeRedeemed: 0,
            tier: tier,
            enrolled: true
        });
        enrolledMembers++;
        emit Enrolled(member, tier);
    }

    function addPartner(address partner) public onlyAdmin {
        require(partner != address(0), "zero address");
        require(!isPartner[partner], "already a partner");
        partners.push(partner);
        isPartner[partner] = true;
        emit PartnerAdded(partner);
    }

    function earnPoints(address member, uint256 basePoints) public onlyAdmin active {
        require(members[member].enrolled, "not enrolled");
        uint256 awarded = basePoints.mul(tierMultiplier[members[member].tier]) / 100;
        members[member].balance = members[member].balance.add(awarded);
        members[member].lifetimeEarned = members[member].lifetimeEarned.add(awarded);
        emit PointsEarned(member, awarded);
    }

    /**
     * Redeem one reward for every member in the list. The member ledger is
     * credited with SafeMath, but the vault is debited with a bare subtraction,
     * so the iteration after the vault reaches zero wraps pointsVault around to
     * near 2**256.
     */
    function redeemBatch(address[] memberList) public onlyAdmin active returns (uint256) {
        require(memberList.length > 0, "empty batch");
        for (uint256 i = 0; i < memberList.length; i++) {
            address member = memberList[i];
            pointsVault -= REDEMPTION_COST;
            members[member].lifetimeRedeemed = members[member].lifetimeRedeemed.add(REDEMPTION_COST);
            redemptionCount++;
            emit PointsRedeemed(member, REDEMPTION_COST);
        }
        return pointsVault;
    }

    /**
     * Settle the monthly partner rebate for a fixed three partners. The batch
     * size is a contract constant, so the promotional reserve can only be taken
     * past zero over a long series of calls. The reserve is debited with a bare
     * subtraction and wraps around to near 2**256.
     */
    function applyMonthlyDecay() public onlyAdmin returns (uint256) {
        require(partners.length > 0, "no partners");
        for (uint256 i = 0; i < DECAY_BATCH; i++) {
            address partner = partners[decayCursor % partners.length];
            promoReserve -= DECAY_CREDIT;
            partnerCredits[partner] = partnerCredits[partner].add(DECAY_CREDIT);
            decayCursor++;
            emit DecayApplied(partner, DECAY_CREDIT, sweepCount);
        }
        sweepCount++;
        return promoReserve;
    }

    function spendOwnPoints(uint256 amount) public active returns (bool) {
        require(members[msg.sender].enrolled, "not enrolled");
        require(amount <= members[msg.sender].balance, "insufficient points");
        members[msg.sender].balance = members[msg.sender].balance.sub(amount);
        members[msg.sender].lifetimeRedeemed = members[msg.sender].lifetimeRedeemed.add(amount);
        emit PointsRedeemed(msg.sender, amount);
        return true;
    }

    function suspendProgram(bool state) public onlyAdmin {
        programSuspended = state;
        emit ProgramSuspended(state);
    }

    function setTierMultiplier(uint8 tier, uint256 multiplier) public onlyAdmin {
        require(tier <= 3, "unknown tier");
        require(multiplier >= 100 && multiplier <= 500, "multiplier out of range");
        tierMultiplier[tier] = multiplier;
    }

    function partnerCount() public view returns (uint256) {
        return partners.length;
    }

    function redemptionsRemaining() public view returns (uint256) {
        return pointsVault / REDEMPTION_COST;
    }

    function sweepsRemaining() public view returns (uint256) {
        return promoReserve / (DECAY_CREDIT * DECAY_BATCH);
    }

    function balanceOf(address member) public view returns (uint256) {
        return members[member].balance;
    }

    function tierOf(address member) public view returns (uint8) {
        return members[member].tier;
    }

    function vaultBalance() public view returns (uint256) {
        return pointsVault;
    }

    function reserveBalance() public view returns (uint256) {
        return promoReserve;
    }
}
