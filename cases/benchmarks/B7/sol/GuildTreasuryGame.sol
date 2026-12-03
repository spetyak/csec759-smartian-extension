pragma solidity ^0.4.25;

/**
 * GuildTreasuryGame
 *
 * On-chain guild bank for a play-to-earn game. Two independent counters can be
 * driven past zero:
 *   - a uint16 charge counter spent one unit per raider, with the raid party
 *     capped at 50, so it wraps after a modest number of mid-sized calls;
 *   - the uint256 guild treasury, paid out eight members at a time by a
 *     contract-fixed batch, so it only wraps after a long run of calls.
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
}

contract GuildTreasuryGame {
    using SafeMath for uint256;

    struct Member {
        uint256 contribution;
        uint256 earned;
        uint32 raidsJoined;
        uint8 rank;
        bool enlisted;
    }

    string public constant guildName = "Ironvale Expedition Guild";
    uint8 public constant decimals = 18;

    // 480,000 IRN back the guild treasury at founding.
    uint256 public constant TREASURY_ENDOWMENT = 480000 * 10 ** 18;
    // Each settled member is paid 150 IRN per dividend sweep.
    uint256 public constant DIVIDEND_PER_MEMBER = 150 * 10 ** 18;
    // Members settled by one call to sweepDividends.
    uint256 public constant DIVIDEND_BATCH = 8;
    // The guild charter grants 600 raid charges.
    uint16 public constant CHARTER_CHARGES = 600;
    // A raid party may not exceed 50 raiders.
    uint256 public constant MAX_PARTY = 50;

    address public guildMaster;
    uint256 public guildTreasury;
    uint16 public remainingCharges;
    uint256 public dividendCursor;
    uint256 public sweepCount;
    uint256 public raidCount;
    uint256 public memberCount;
    bool public questsPaused;

    address[] public roster;
    mapping(address => Member) public members;
    mapping(address => uint256) public lootCredit;
    mapping(uint8 => uint256) public rankBonus;

    event Enlisted(address indexed member, uint8 rank);
    event RaidCompleted(uint256 indexed raid, uint256 partySize, uint16 chargesLeft);
    event LootAwarded(address indexed member, uint256 amount);
    event DividendPaid(address indexed member, uint256 amount, uint256 sweep);
    event TreasuryFunded(uint256 amount, uint256 newBalance);
    event QuestsPaused(bool paused);

    modifier onlyGuildMaster() {
        require(msg.sender == guildMaster, "caller is not the guild master");
        _;
    }

    modifier questsActive() {
        require(!questsPaused, "quests are paused");
        _;
    }

    constructor() public {
        guildMaster = msg.sender;
        guildTreasury = TREASURY_ENDOWMENT;
        remainingCharges = CHARTER_CHARGES;
        rankBonus[0] = 0;
        rankBonus[1] = 25 * 10 ** 18;
        rankBonus[2] = 60 * 10 ** 18;
        roster.push(msg.sender);
        members[msg.sender] = Member({
            contribution: 0,
            earned: 0,
            raidsJoined: 0,
            rank: 2,
            enlisted: true
        });
        memberCount = 1;
    }

    function enlist(address member, uint8 rank) public onlyGuildMaster {
        require(member != address(0), "zero address");
        require(rank <= 2, "unknown rank");
        require(!members[member].enlisted, "already enlisted");
        members[member] = Member({
            contribution: 0,
            earned: 0,
            raidsJoined: 0,
            rank: rank,
            enlisted: true
        });
        roster.push(member);
        memberCount++;
        emit Enlisted(member, rank);
    }

    function contribute(uint256 amount) public questsActive {
        require(members[msg.sender].enlisted, "not enlisted");
        require(amount > 0, "amount is zero");
        members[msg.sender].contribution = members[msg.sender].contribution.add(amount);
        guildTreasury = guildTreasury.add(amount);
        emit TreasuryFunded(amount, guildTreasury);
    }

    /**
     * Run a raid with the supplied party. One charter charge is spent per
     * raider, and remainingCharges is a uint16 reduced by a bare subtraction,
     * so the raider that spends the last charge is followed by one that wraps
     * the counter around to 65535 and restores the guild's raid allowance.
     */
    function runRaid(address[] party) public onlyGuildMaster questsActive returns (uint16) {
        require(party.length > 0, "empty party");
        require(party.length <= MAX_PARTY, "party exceeds MAX_PARTY");
        for (uint256 i = 0; i < party.length; i++) {
            address raider = party[i];
            remainingCharges -= 1;
            lootCredit[raider] = lootCredit[raider].add(rankBonus[members[raider].rank]);
            members[raider].raidsJoined++;
            emit LootAwarded(raider, rankBonus[members[raider].rank]);
        }
        raidCount++;
        emit RaidCompleted(raidCount, party.length, remainingCharges);
        return remainingCharges;
    }

    /**
     * Pay the dividend to a contract-fixed batch of eight roster slots. The
     * member ledger is credited with SafeMath, but the treasury is debited with
     * a bare subtraction, so the call after the treasury reaches zero wraps
     * guildTreasury around to near 2**256.
     */
    function sweepDividends() public onlyGuildMaster returns (uint256) {
        require(roster.length > 0, "empty roster");
        for (uint256 i = 0; i < DIVIDEND_BATCH; i++) {
            address member = roster[dividendCursor % roster.length];
            guildTreasury -= DIVIDEND_PER_MEMBER;
            members[member].earned = members[member].earned.add(DIVIDEND_PER_MEMBER);
            lootCredit[member] = lootCredit[member].add(DIVIDEND_PER_MEMBER);
            dividendCursor++;
            emit DividendPaid(member, DIVIDEND_PER_MEMBER, sweepCount);
        }
        sweepCount++;
        return guildTreasury;
    }

    function claimLoot() public returns (uint256) {
        uint256 amount = lootCredit[msg.sender];
        require(amount > 0, "nothing to claim");
        lootCredit[msg.sender] = 0;
        emit LootAwarded(msg.sender, amount);
        return amount;
    }

    function grantCharges(uint16 extra) public onlyGuildMaster {
        require(extra > 0, "extra is zero");
        require(uint256(remainingCharges) + uint256(extra) <= 65535, "charge cap exceeded");
        remainingCharges += extra;
    }

    function setRankBonus(uint8 rank, uint256 bonus) public onlyGuildMaster {
        require(rank <= 2, "unknown rank");
        rankBonus[rank] = bonus;
    }

    function pauseQuests(bool state) public onlyGuildMaster {
        questsPaused = state;
        emit QuestsPaused(state);
    }

    function rosterSize() public view returns (uint256) {
        return roster.length;
    }

    function sweepsRemaining() public view returns (uint256) {
        return guildTreasury / (DIVIDEND_PER_MEMBER * DIVIDEND_BATCH);
    }

    function raidsRemaining() public view returns (uint256) {
        return uint256(remainingCharges) / MAX_PARTY;
    }

    function earnedBy(address member) public view returns (uint256) {
        return members[member].earned;
    }

    function creditOf(address member) public view returns (uint256) {
        return lootCredit[member];
    }

    function treasuryBalance() public view returns (uint256) {
        return guildTreasury;
    }
}
